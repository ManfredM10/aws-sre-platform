#!/usr/bin/env python3
"""lab7-responder: keeps DENY rules in one NACL in sync with the Splunk block list.

Runs every 2 minutes (systemd timer). Reads /lab7/enforce from SSM Parameter Store:
  "false" -> dry-run: only logs what it would change
  "true"  -> applies the changes
  "clear" -> emergency: removes every rule it manages
It only touches inbound DENY rules numbered rule_min..rule_max. If it can't read the
block list or the Splunk certificate doesn't match the pin, it changes nothing.
"""
import hashlib
import http.client
import ipaddress
import json
import ssl
import sys
import time

import boto3

CONFIG = "/etc/lab7-responder.json"


def log(level, msg, **fields):
    print(json.dumps({"level": level, "msg": msg, **fields}), flush=True)


def fetch_block_list(cfg, token):
    # Splunk's REST port uses its self-signed default certificate, so normal CA
    # validation can't work. Instead we pin the exact certificate (its SHA-256).
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    conn = http.client.HTTPSConnection(cfg["splunk_host"], cfg["splunk_port"], context=ctx, timeout=15)
    try:
        conn.connect()
        seen = hashlib.sha256(conn.sock.getpeercert(binary_form=True)).hexdigest()
        expected = cfg["cert_sha256"].lower().replace(":", "")
        if seen != expected:
            raise RuntimeError(f"certificate pin mismatch (got {seen})")
        # The token is only sent after the certificate check passed.
        conn.request("GET", cfg["kv_path"], headers={"Authorization": f"Bearer {token}"})
        resp = conn.getresponse()
        body = resp.read()
    finally:
        conn.close()
    if resp.status != 200:
        raise RuntimeError(f"Splunk returned HTTP {resp.status}")
    return json.loads(body)


def desired_cidrs(rows, cfg, now):
    protected = [ipaddress.ip_network(c) for c in cfg["protected"]]
    candidates = []
    for row in rows:
        ip_text = str(row.get("src_ip", "")).strip()
        try:
            ip = ipaddress.ip_address(ip_text)
            expires = float(row.get("expires", 0))
            last_seen = float(row.get("last_seen", 0))
        except ValueError:
            log("WARN", "skipping invalid row", row=row)
            continue
        if ip.version != 4 or not ip.is_global:
            log("WARN", "skipping non-public address", ip=ip_text)
            continue
        if any(ip in net for net in protected):
            log("WARN", "skipping protected address", ip=ip_text)
            continue
        if expires <= now:
            continue
        candidates.append((last_seen, f"{ip}/32"))
    candidates.sort(reverse=True)
    result = []
    for _, cidr in candidates:
        if cidr not in result:
            result.append(cidr)
    return result[: cfg["max_blocks"]]


def current_rules(ec2, cfg):
    acl = ec2.describe_network_acls(NetworkAclIds=[cfg["nacl_id"]])["NetworkAcls"][0]
    rules = {}
    for entry in acl["Entries"]:
        if (not entry["Egress"] and entry["RuleAction"] == "deny"
                and cfg["rule_min"] <= entry["RuleNumber"] <= cfg["rule_max"]):
            rules[entry.get("CidrBlock")] = entry["RuleNumber"]
    return rules


def plan(current, desired, cfg):
    to_remove = {cidr: num for cidr, num in current.items() if cidr not in desired}
    to_add = [cidr for cidr in desired if cidr not in current]
    in_use = set(current.values()) - set(to_remove.values())
    free = [n for n in range(cfg["rule_min"], cfg["rule_max"] + 1) if n not in in_use]
    return to_remove, list(zip(to_add, free))


def main():
    with open(CONFIG) as f:
        cfg = json.load(f)
    ssm = boto3.client("ssm", region_name=cfg["region"])
    ec2 = boto3.client("ec2", region_name=cfg["region"])

    mode = ssm.get_parameter(Name=cfg["enforce_param"])["Parameter"]["Value"].strip().lower()
    if mode == "clear":
        desired = []
    else:
        token = ssm.get_parameter(Name=cfg["token_param"], WithDecryption=True)["Parameter"]["Value"]
        try:
            rows = fetch_block_list(cfg, token)
        except Exception as exc:  # fail static: never change the NACL on bad input
            log("ERROR", "could not read block list, NACL left unchanged", error=str(exc))
            return 2
        desired = desired_cidrs(rows, cfg, time.time())

    current = current_rules(ec2, cfg)
    to_remove, to_add = plan(current, desired, cfg)
    applying = mode in ("true", "clear")
    log("INFO", "sync", mode=mode if applying else "dry-run", desired=desired,
        current=sorted(current), would_add=[c for c, _ in to_add], would_remove=sorted(to_remove))
    if not applying:
        return 0

    for cidr, num in to_remove.items():
        ec2.delete_network_acl_entry(NetworkAclId=cfg["nacl_id"], RuleNumber=num, Egress=False)
        log("INFO", "unblocked", cidr=cidr, rule=num)
    for cidr, num in to_add:
        ec2.create_network_acl_entry(NetworkAclId=cfg["nacl_id"], RuleNumber=num, Protocol="-1",
                                     RuleAction="deny", Egress=False, CidrBlock=cidr)
        log("INFO", "blocked", cidr=cidr, rule=num)
    return 0


if __name__ == "__main__":
    sys.exit(main())
