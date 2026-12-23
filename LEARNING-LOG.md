# Learning log

## Week 1 — IAM + VPC
- **Built:** VPC with 2 public + 2 private subnets across 2 AZs, IGW, public route table, SG. All via AWS CLI.
- **Predicted / confirmed:** public instance reaches internet (OK), private does not (FAIL).
- **Broke:** exposed an access key in a screenshot → rotated it via CLI without printing the secret.
- **Incident:** `UnauthorizedOperation` on ec2:DescribeVpcs as admin. Hypotheses: region SCP / EC2-wide SCP / legacy config.
  Tested 7 regions → only us-east-2 allowed. Root cause: org SCP restricting regions.
- **Understood:** public = route to IGW + public IP. SG remembers connections (stateful).
  Keys answer *who*; routes answer *where*. Explicit deny always wins.

## Week 2 — prep
- **Secret found in a public repo:** Slack webhook URL hardcoded in alertmanager config (restaurant-simulation-API).
  Revoked it in Slack (the step that actually closes it — it remains in git history), replaced it with a placeholder,
  untracked a committed venv. Lesson: secrets come from a secret store or env var (Alertmanager supports `api_url_file`), never the repo.

## 2026-11-10 — Unknown EC2 instance found during pre-flight check
- Detect: pre-flight check showed a running t3.micro not in my lab inventory.
- Investigate: CloudTrail RunInstances on 2026-10-27 (my own console test). Default VPC,
  SG launch-wizard-1 (console wizard), public IP, SSH key, no IAM role.
- Evidence: 1,534 "Invalid user" SSH attempts in 14 days; top 5 source IPs = 80% of attempts.
- Contain/Eradicate: terminated the instance, deleted the SG, verified no Elastic IPs left.
- Lesson: ClickOps resources drift outside the design and get attacked within hours.
  From Lab 1 on, everything is built with Terraform; admin access goes through SSM, not port 22.

## 2026-11-16 — Week 2: ALB + EC2 + RDS + alerting, and a game day
- Built: EC2 bootstrapped by user-data (Docker build of my API, ready in ~86 s), ALB + target group
  (health check /menu), private RDS PostgreSQL, CloudWatch alarm on UnHealthyHostCount -> SNS email.
- Verified the security chain: direct :5000 blocked; RDS resolves to a private IP, :5432 blocked from my
  laptop and open from the app instance. Admin access only through SSM (no port 22, no keys).
- Game day: `ssm send-command docker stop` -> expected 503, got 502. With all targets unhealthy the ALB
  fails open; 503 only means no registered targets. ALARM and OK emails both arrived.
- Teardown: `ResourceInUse` deleting the target group right after the ALB = eventual consistency.
  Checked LoadBalancerArns was empty and retried. Verified nothing left running.
- Finding to fix in Lab 1: /metrics is reachable through the ALB.

## Lab 2 — Ansible hardening over SSM (8 Dec 2026)
- **Built:** Terraform EC2 with no inbound rules + IAM role for SSM; Ansible over `amazon.aws.aws_ssm` applying a
  hardening role, with a separate read-only audit playbook (`sshd -T` + assert).
- **Broke / fixed:** idempotency failed twice — ufw's sysctl.conf flapping `log_martians`, and `/run/sshd` wiped at boot
  (tmpfs). Fixed both at the root cause and proved it with reboots.
- **Finding:** an unmanaged `00-intruso.conf` re-enabled root login; config management said `changed=0`, the
  effective-config audit failed. Added an allowlist so the role removes unauthorized drop-ins.
- **Understood:** change = declared state; compliance = effective state. You need both.

## Lab 3 — AWS → GCP log forwarding with TLS (9–12 Dec 2026)
- **Built:** SSH honeypot in AWS (port 22 open, no keys, managed over SSM) + Universal Forwarder installed by an
  Ansible role (SHA-512 checked, random admin seed, least-privilege file access). auth.log goes to Splunk in GCP.
- **Broke / fixed:** the indexer disk was below Splunk's 5 GB minimum, so it stopped listening and the search head
  stopped searching. Followed the logs from both ends, grew both disks to 40 GB live, ingestion resumed with no loss.
- **Security:** own CA on my laptop, TLS-only receiver on 9998 with server cert verification and CN check, old 9997
  path for the sensor removed. tcpdump before/after: 55 readable words in 30 s → 0.
- **Understood:** "configured" and "listening" are different things; check the resource before the config. And a
  pipeline isn't secure because the config says SSL — capture the traffic and look.

## Lab 4 — SSH detections as code (14 Dec 2026)
- **Built:** macro + 3 scheduled alerts (T1110, T1136.001, T1078) + SOC dashboard, packaged as a Splunk app from this
  repo. My home IPs are an allowlist kept outside git and added at build time.
- **Data first:** normalized sshd messages before writing rules. Each attempt logs two lines; counting lines doubles the
  numbers. Bots only try 7 usernames, mostly cloud defaults.
- **Broke / fixed:** fixed 1h windows split an attack and hid 12 attempts under the threshold → overlapping windows
  (every 15 min over 60). Threshold chosen from percentiles, not guessed.
- **Tested:** fired every alert myself (fake account, real login with a temporary key from Cloud Shell, 25 failed logins).
- **Understood:** an alert only sees its own window after it exists; and a quiet detection proves nothing until you
  make it fire.

## Lab 7 — automatic response: Splunk block list → AWS NACL (16–23 Dec 2026)
- **Built:** Splunk keeps a block list (KV store, 24 h expiry, allowlist, max 10). A responder in AWS with no inbound
  ports reads it every 2 min over HTTPS with a least-privilege token and syncs DENY rules into the sensor's NACL.
- **Safety first:** dry-run by default, kill switch (`false` / `true` / `clear`), certificate pinning, fail static,
  protected IPs, IAM limited to one NACL, sandboxed systemd service.
- **Proved it:** fake fingerprint → refused and changed nothing; full loop with no hands: attack → block in 3 min 34 s;
  from the attacker's side the banner turned into `Connection timed out`.
- **Understood:** IP blocking is a speed bump, not a wall. Cloud Shell changed IP three times and got past each block.
- **Bug in my own logic:** expiry counted from the last search run that still saw the IP, not from its last attempt,
  so blocks lasted ~25 h instead of 24. Found it by reading the timestamps (all ending in :00). Fixed with `max(_time)`.
