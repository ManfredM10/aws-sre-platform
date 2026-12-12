# Lab 3 — Forwarding SSH attack logs from AWS to Splunk in GCP

I wanted real attack data for my Splunk detections (Lab 4), and I wanted to practice collecting logs across clouds.
So I put a small Ubuntu box in AWS with port 22 open to the internet and no SSH keys at all, installed the Splunk
Universal Forwarder on it with Ansible, and shipped `/var/log/auth.log` to my Splunk indexer in GCP over TLS.

Nobody can log in to the sensor: password auth is off, root login is off, and the instance has no key pair. Bots still
try, and every attempt ends up in Splunk. I manage the box through SSM, not SSH.

## How it fits together
~~~
 Laptop (WSL)                 AWS us-east-2                         GCP us-central1
 Terraform  ──────────►  lab3-sensor (t3.micro, Ubuntu 24.04)
 Ansible ── SSM ─────►     sshd :22 open to 0.0.0.0/0, no keys      splunk-indexer
 lab CA (ca.key stays      Universal Forwarder ── TLS :9998 ──────►   index aws_linux
 on the laptop)            Elastic IP 3.131.211.246                  splunk-search-head (UI)
~~~
- `infra/` — Terraform: EC2, Elastic IP, SG with only 22 inbound, IAM role for SSM, S3 bucket for Ansible file
  transfer. Reads the Lab 1 network with data sources. Own state key in the shared S3 backend.
- `ansible/` — `site.yml` applies two roles. `hardening` is the same role from Lab 2 (used in place, not copied).
  `splunk_uf` is new.
- GCP side (done with gcloud, not in code yet): static IP for the indexer, a TLS receiver on 9998, and a firewall
  rule that only lets the sensor's Elastic IP reach 9998.

## What the `splunk_uf` role does
- Downloads the forwarder package and checks it against the SHA-512 Splunk publishes before installing it.
- First-start admin password is random (24 chars), written once to `user-seed.conf` with `no_log`, never stored.
  Nobody needs to log in to a forwarder.
- Adds the `splunkfwd` user to `adm` so it can read `auth.log` without running as root.
- Puts its config in an app (`etc/apps/lab3_sensor`): `auth.log` → index `aws_linux`, sourcetype `linux_secure`.
- Management port bound to 127.0.0.1. In practice the forwarder listens on nothing from outside.
- Output to the indexer with `useACK`, `useSSL`, `sslVerifyServerCert` and a CN check (`splunk-indexer`). It only
  trusts certificates signed by my lab CA.

I had to change the Lab 2 hardening role for this: it enables ufw with "deny incoming", which would have hidden the
honeypot. I added `hardening_ufw_allow_tcp` (empty by default, so Lab 2 behaves the same) and the sensor sets `[22]`.

## TLS
I created a small CA on my laptop with openssl and issued a server certificate for the indexer (SAN = its static IP).
The CA private key never leaves the laptop; only `ca.pem` goes to the sensor. I opened a separate TLS-only receiver
on 9998 for traffic that crosses the internet and left 9997 as it was for the forwarder that lives inside GCP's VPC.
After switching, I removed the firewall rule that allowed the sensor to reach 9997.

Before/after, capturing the forwarder's traffic for 30 seconds with tcpdump:

| | 9997 (plain) | 9998 (TLS) |
|---|---|---|
| Bytes captured | 11,131 | 24,703 |
| Readable words found (`INFO`, `metrics`, `lab3-sensor`) | 55 | 0 |

## Results
- First afternoon: 784 events, about 270 of them login attempts or pre-auth disconnects from IPs that aren't mine,
  including `root` attempts and a scanner from inside AWS (3.129.187.38).
- Hardening and forwarder playbooks both idempotent (`changed=0` on the second run).
- Evidence (outputs and screenshots) in [evidencia/](evidencia/).

## Things that went wrong
1. **The indexer ran out of disk.** The forwarder first said `timed out` (GCP firewall, expected), then after I opened
   the port it went into quarantine with `Connection refused`. The indexer's log had the answer: 3.2 GB free, below
   Splunk's 5 GB `minFreeSpace`, so it had blocked its queues and stopped listening on 9997 hours earlier. The search
   head had the same problem and refused to run searches. I grew both disks from 20 to 40 GB without downtime
   (`gcloud compute disks resize`, `growpart`, `xfs_growfs`) and the indexer reopened the port by itself.
   This also explained something odd from that morning: 9997 was configured but not listening. It wasn't a config
   problem, it was the disk. No events were lost — the forwarder keeps its read position and waits for ACKs.
2. **Wrong package.** I copied the download link for `linux-arm64`. The sensor is x86_64, so the package would not
   have installed. Fixed the URL and took the hash from the matching `.sha512` file.
3. **Ansible over SSM hung** on a 40-second `tcpdump` that printed nothing until the end. The SSM connection plugin
   gave up waiting. I ran the capture in the background, wrote it to a file, and read the file in a second command.

## Open findings / accepted risks
- The forwarder's own management port uses Splunk's default certificate (Splunk warns about it in the log). Accepted
  for now because that port only listens on 127.0.0.1.
- `firewalld` on the indexer is in the `trusted` zone (accept everything), so the GCP firewall is the only layer.
- The default GCP rules still allow SSH and RDP from 0.0.0.0/0.
- GCP firewall rules were created by hand with gcloud. They should be in Terraform.
- Splunk Web (8000) is allowed from my home IP, which changes often. Plan: close it and use an IAP/SSH tunnel.
- The forwarder inside GCP still sends on 9997 in plain text over the VPC.

## Cost
AWS: t3.micro + Elastic IP, about US$0.40/day while it runs. GCP: +40 GB of pd-standard across the two disks,
about US$1.60/month, paid from credits.
