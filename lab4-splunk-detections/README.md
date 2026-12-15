# Lab 4 — SSH detections in Splunk, written as code

The honeypot from Lab 3 had been collecting real SSH attacks for five days (about 4,500 auth.log events). In this lab
I looked at that data, wrote detections for it, turned them into scheduled alerts, tested every one of them by
attacking my own sensor, and then moved everything (macro, alerts, dashboard) into a Splunk app that lives in this repo.

## What's in here
~~~
app/lab4_ssh_detections/
  default/macros.conf          `ssh_events`: turns raw sshd lines into src_ip, user, pid, action
  default/savedsearches.conf   the three alerts (schedule, time window, throttling, severity)
  default/data/ui/views/       soc_sensor.xml — the dashboard
  lookups/trusted_ips.csv.example
build.sh                       packages the app (.spl); adds my real allowlist from outside the repo
~~~
Install: `./build.sh`, then Splunk Web → Apps → Manage Apps → Install app from file. The real `trusted_ips.csv` has my
home IPs, so it is not committed; `build.sh` copies it in from `~/.lab4/` at packaging time.

## Looking at the data first
Before writing any rule I normalized the sshd messages (replace IPs, ports and usernames with placeholders, then count)
to see what actually shows up:

| Pattern | Count |
|---|---|
| `Invalid user <U> from <IP>` | 663 |
| `Connection closed by invalid user <U> <IP> [preauth]` | 662 |
| `Connection closed by authenticating user <U> <IP> [preauth]` | 528 |
| `Connection closed/reset by <IP>` (no user) | ~180 |
| banner / kex errors, `Unable to negotiate` (old ssh-rsa clients) | ~60 |

Two things came out of this. Every invalid-user attempt writes two lines, so counting lines doubles the numbers — the
macro only counts the `]: Invalid user` line and I count attempts with `dc(pid)` (one sshd pid per connection). And
the usernames are almost all cloud image defaults: root 335, user 324, ubuntu 193, debian 176, admin 159. Seven names
in ~1,200 attempts. These bots sweep cloud IP ranges looking for fresh instances.

I first looked at only 50 recent events and concluded there were hardly any `Invalid user` lines. That was wrong —
the full five days told a different story. Lesson noted.

The other half of auth.log was not SSH: CRON, sudo (my own Ansible runs over SSM) and a few useradd/usermod lines. I
traced each account creation to something I did: cloud-init at first boot (ubuntu), the SSM agent on my first session
(ssm-user), the forwarder package (splunkfwd) and my Ansible role adding splunkfwd to `adm` 13 seconds later.

## Detections
| Alert | ATT&CK | Logic | Schedule | Throttle | Severity |
|---|---|---|---|---|---|
| D1 SSH brute force | T1110 | ≥ 20 attempts (`dc(pid)`) from one untrusted IP | every 15 min over last 60 min | per `src_ip`, 60 min | medium |
| D3 Unexpected local account | T1136.001 | `useradd` of a user not in ubuntu / ssm-user / splunkfwd | every 5 min over last 15 min | per user, 60 min | high |
| D4 SSH login from untrusted IP | T1078 | any `Accepted` from an IP not in the allowlist | every 5 min over last 15 min | per `src_ip`, 60 min | critical |

D1 also tags the result as high severity when the attacker tried `root` or `ubuntu`, so I didn't need a separate rule
for privileged accounts.

**Choosing the threshold.** I didn't pick 20 out of the air. Per IP per hour, the attempt counts were p50 = 2,
p90 = 268, max = 442. IPs either knock once or twice, or hammer hundreds of times; nothing in between. 20 sits far
from both groups. It's only 17 IP-hour windows of data, so I'll revisit it.

**The blind spot I found.** My first version used `bin _time span=1h`. One attacker (183.242.200.142) ran from 17:32
to 18:07: 406 attempts landed in one hour and 12 in the next, and those 12 were under the threshold. Someone doing 19
attempts an hour all day would never trigger it. I checked the history with `streamstats time_window=60m` (sliding
window) and the alert now runs every 15 minutes over the last 60, so windows overlap and throttling stops the same IP
from alerting four times in a row.

**A bug of mine.** `min(_time)` after `bin` returned the rounded hour, so every attack showed 0 minutes. I had to keep
the real time in another field before binning.

## Testing (purple team)
A detection that never fired is a detection I can't trust, so I triggered each one on purpose:
- **D3:** created `backdoor_test` with Ansible. It showed up in Splunk about 26 seconds later, and the scheduled alert
  fired on its own. Deleted the user afterwards.
- **D4:** generated an ed25519 key in Cloud Shell (a Google IP, not in my allowlist), authorized it on the sensor for a
  few minutes, logged in, and the search caught `Accepted publickey for ubuntu from 136.72.22.167`. The log even
  records the key fingerprint, and it matched the key I generated — in a real incident that tells you which key was
  stolen. Removed the key and confirmed `Permission denied` again. (That login is the red "1" on the dashboard.)
- **D1:** 25 failed logins from Cloud Shell; the alert fired at its next run.

The thing that confused me most: an alert only sees events inside its own window, after it exists. My first D3 test
happened before I had saved the alert as a scheduled alert (I had saved it as a report), so nothing fired. Create the
alert first, then generate the event. `index=_internal sourcetype=scheduler` shows every run, result count and action,
which is how I figured out what was going on.

## What the data showed
- First brute-force attempt arrived 63 minutes after the sensor got its public IP.
- Biggest attacker: 144.2.102.5 (Switzerland), 442 attempts in 5 minutes, about 88 per minute.
- 0 successful logins from untrusted IPs, except my own test.

## Open items
- The map and "users" panels don't filter my allowlist or my test users (`prueba*`).
- `splunkfwd` was created with `/bin/bash`; a service account should have `nologin`.
- Splunk ships a "Near Critical Disk Usage" alert (disabled by default). Turned on, it would have warned me before the
  disk filled up in Lab 3. Monitoring the SIEM itself is part of the job.
- Alerts only go to Triggered Alerts. Lab 7 will add an action (block the IP).
