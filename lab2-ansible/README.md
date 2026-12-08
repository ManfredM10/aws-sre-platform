# Lab 2 — Ansible hardening over SSM (no inbound ports)

Terraform builds an Ubuntu 24.04 EC2 instance with **zero inbound rules**; Ansible configures and hardens it through
**AWS Systems Manager** (the instance calls out over HTTPS — no SSH, no port 22, no keys). A separate read-only audit
playbook checks the **effective** SSH configuration, and the hardening role defends itself against unauthorized changes.

## Architecture
~~~
 Laptop (WSL)                         AWS us-east-2
 Terraform ──► EC2 lab2-hardening (pub-a, VPC sre-lab via data sources)
                 SG: no inbound · IMDSv2 · encrypted gp3 · IAM role: SSM + scoped S3
 Ansible ────► SSM API (443) ◄── SSM Agent (outbound) ; module files via S3 bucket
~~~
- `infra/` — own state key in the shared S3 backend; the Lab 1 network is only *read* (`data` sources), never managed here.
- `ansible/` — inventory generated from `terraform output` (host = instance ID), `amazon.aws.aws_ssm` connection.
- `site.yml` (change) applies the `hardening` role; `verify.yml` (audit, read-only) asserts the baseline from `sshd -T`.

## Hardening baseline (role `hardening`)
SSH drop-in `01-hardening.conf` (wins over vendor files: sshd keeps the first value) — `PermitRootLogin no`,
`PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `MaxAuthTries 3`, `LoginGraceTime 30`, `X11Forwarding no`,
client alive 300/2, legal banner — installed only after `sshd -t` validation, restart via handler. Plus unattended
security upgrades, network sysctl hardening, and ufw (deny incoming — safe because management is outbound SSM).

## Change process (ITIL-style) and results — see [evidencia/](evidencia/)
| Step | Result |
|---|---|
| Audit before (`verify.yml`) | **FAIL** — `permitrootlogin without-password`, `maxauthtries 6`, `x11forwarding yes`, no banner |
| Plan (`--check --diff`) | Diff of every file/setting to change |
| Apply (`--diff`) | Changes applied, SSH restarted by handler |
| Audit after | **PASS** |
| Idempotency after a **reboot** | `changed=0` (after two fixes below) |

## Findings
1. **`--check` is a prediction, not a guarantee.** With ufw inactive, the module reported default-policy changes that the
   real run found unnecessary. The audit after the change is the source of truth.
2. **Flapping (`log_martians`).** ufw re-applies `/etc/ufw/sysctl.conf` (`log_martians=0`) when enabled and at boot,
   undoing the role's sysctl → `changed=1` on every run. Fixed at the source by aligning ufw's file (one source of truth),
   not by masking the result.
3. **`/run/sshd` lives in tmpfs.** On Ubuntu 24.04 sshd is socket-activated; with no SSH logins it never starts, so the
   directory `sshd -t` needs disappears at every boot → `changed=1` after reboots. Fixed with `systemd-tmpfiles`.
4. **Config management only sees what it declares.** An "intruder" dropped `00-intruso.conf` (`PermitRootLogin yes`) via
   `ssm send-command`: the role's `--check` reported `changed=0`, while the effective-config audit **failed**. Defense:
   an **allowlist** of SSH drop-ins — any other `.conf` is removed and SSH restarted. Re-run: intruder removed, audit
   PASS, then `changed=0`. Same lesson as the unmanaged SG rule in Lab 1: pair IaC/config management with audits of the
   effective state (and CloudTrail records who ran the command).

## Cost
One t3.micro for ~1.5 h, destroyed with `terraform destroy` at the end of the session.
