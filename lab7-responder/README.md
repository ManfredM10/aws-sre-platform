# Lab 7 — Automatic blocking of SSH brute force (Splunk → AWS NACL)

In Lab 4 my alerts told me when someone was hammering the honeypot. In this lab the system acts on it: when Splunk
sees 20 or more SSH attempts from one IP in an hour, a small instance in AWS adds a DENY rule for that IP to the NACL
in front of the sensor. The block is lifted on its own 24 hours after the last attempt.

## How it works
~~~
 Splunk (GCP)                                          AWS
 scheduled search, every 5 min                         lab7-responder (no inbound ports)
   D1 logic → lab7_block_list (KV store)   ◄── HTTPS ──  every 2 min: read list, sync NACL
   expires 24 h after last attempt          :8089 only   DENY rules 10–19 in the sensor's NACL
                                            from 1 IP
~~~
- `../lab4-splunk-detections` (app 1.1.0): the KV store collection, the scheduled search, and a `lab7_responder` role
  with no capabilities and no index access.
- `infra/`: Terraform for the responder (EC2, Elastic IP, IAM, kill switch parameter).
- `ansible/`: the Lab 2 hardening role plus `lab7_responder` (Python script, config, systemd service and timer).

## Design decisions
- **Pull, not push.** The responder asks Splunk; nothing in AWS accepts inbound connections. The only new opening is
  Splunk's 8089, allowed in GCP from the responder's Elastic IP only. Push (a webhook) would react faster but needs a
  public endpoint in AWS.
- **A separate instance, not the sensor.** The sensor is exposed to the internet on purpose. If it held the credentials
  that edit the firewall, whoever took it over could unblock themselves.
- **NACL, not a security group.** Security groups can only allow; NACLs can deny. Rules 10–19 are evaluated before the
  default "allow all" (100).
- **Least privilege on both sides.** In AWS the role can only edit that one NACL (by ARN) and read `/lab7/*`
  parameters. In Splunk the token's user can read the block list and nothing else; I tested both: reading the list
  works, a search on `aws_linux` returns "insufficient permission".
- **The token never touches Terraform.** I put it in SSM Parameter Store (SecureString) by hand, because anything
  Terraform creates ends up in the state file.
- **Certificate pinning.** Splunk's REST port uses its default self-signed certificate, so normal validation can't
  work. The script checks the SHA-256 of that exact certificate and only then sends the token. I read the fingerprint
  from the responder (over the network) and from the file on the search head; they matched.
- **Sandboxed service.** It runs as a systemd `DynamicUser` with `ProtectSystem=strict`, no capabilities, no home.

## Safety rails
| Rail | How |
|---|---|
| Never block my own things | Splunk servers, sensor, responder and my home IPs are protected in the script |
| Only public IPv4 | private, loopback and other non-global addresses are skipped |
| Limited blast radius | max 10 IPs, and the script only touches DENY rules 10–19 |
| Blocks expire | 24 h after the last attempt (the search drops the IP, the script removes the rule) |
| Kill switch | SSM `/lab7/enforce`: `false` = dry-run, `true` = enforce, `clear` = remove every block |
| Fail static | if Splunk can't be read or the certificate doesn't match, the NACL is left unchanged |

## Tests
1. **Dry run first.** Logged `would_add: 35.237.179.166/32` and changed nothing.
2. **Fail static.** I changed two characters of the pinned fingerprint. The script refused (`certificate pin
   mismatch`), exited 2, systemd marked the service failed, and the NACL was untouched. `ansible-playbook --diff`
   then showed and reverted my hand edit (`changed=1`).
3. **Enforce.** `blocked 35.237.179.166/32 rule 10`. The sensor's forwarder stayed connected to the indexer.
4. **The full loop with nobody touching anything.** Attack from Cloud Shell at 18:06:59 UTC, Splunk ran at 18:10,
   the responder blocked the IP at 18:10:33. Time to respond: **3 minutes 34 seconds**. Worst case is about 7 minutes
   (5-minute search + 2-minute timer).
5. **What the attacker sees.** Before: the login banner and `Permission denied`. Eight minutes after the attack, from
   the same IP: `Connection timed out`. The packets stop at the subnet edge.
6. **Kill switch.** `clear` removed all three rules in one run; `true` put them back.
7. **Expiry.** 35.237.179.166 left the list at 18:20 UTC and the responder removed its rule at 18:21, with nobody
   touching anything. It took 25 hours, not 24 (see the bug below).
8. **Overnight.** 256 runs, no errors, no new blocks: no IP reached 20 attempts in an hour, so no false positives either.

## What I learned
- **Blocking by IP has a hard limit.** Cloud Shell changed its public IP three times during testing, and each time the
  "attacker" walked right past the previous block. Real botnets do the same. This slows down noisy bots; the actual
  protection of the sensor is still no passwords and no keys.
- **My expiry was off by an hour.** The search set `last_seen = now()` every time it saw an IP with 20+ attempts in
  the last 60 minutes. After an attack ends, the IP keeps showing up in that window for another hour, and every run
  pushed `last_seen` forward. So blocks lasted about 25 hours, and every `last_seen` ended in `:00` (the time of the
  run, not of the attack). Fixed in app 1.1.1 with `max(_time)`, the time of the real last attempt.
- **Terraform isn't all or nothing.** My account is on the AWS free plan, which rejected `t3.nano`. The apply stopped
  after 9 of 11 resources; after switching to `t3.micro` the next plan only created the 2 missing ones.
- **The NACL is the VPC's default one,** shared by all four subnets, and it is stateless. If the script ever blocked
  the indexer's IP, the forwarder's return traffic would be dropped too. That's why the Splunk servers are protected.
- **Accepted trade-offs.** If Splunk is down, current blocks stay until it comes back. If Splunk regenerates its
  certificate, the responder stops (safely) until I re-pin it; a real certificate on port 8089 would fix that.

## Teardown
Order matters: `clear` first, so no DENY rules are left behind in a NACL that Terraform doesn't manage; then
`terraform destroy`, the GCP firewall rule, the SSM parameters and the Splunk token.

## Cost
Two `t3.micro` instances (sensor + responder) plus Elastic IPs while the lab ran, on the free plan.
