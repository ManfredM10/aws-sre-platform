# aws-sre-platform

A lab I built to move from Linux and security support into cloud and DevOps work.

It is one small system, built in steps: a server in AWS that is created with code, locked down with code, watched by Splunk, and able to block its own attackers. Each folder is one step, with its own README and the evidence from my terminal.

I did it on a free-tier AWS account and trial credits in GCP, from WSL on my laptop.

## What it does

```mermaid
flowchart LR
  bots(["Internet bots"])

  subgraph laptop["My laptop (WSL)"]
    tf["Terraform"]
    ans["Ansible"]
  end

  subgraph aws["AWS us-east-2"]
    sensor["SSH sensor (EC2)<br/>port 22 open, no keys"]
    resp["Responder (EC2)<br/>runs every 2 min"]
    nacl["Network ACL"]
  end

  subgraph gcp["GCP us-central1"]
    idx["Splunk indexer"]
    sh["Splunk search head<br/>detections, dashboard, block list"]
  end

  bots -->|"SSH login attempts"| sensor
  tf -->|"creates"| sensor
  ans -->|"configures over SSM"| sensor
  sensor -->|"auth.log over TLS"| idx
  idx --> sh
  resp -->|"reads the block list"| sh
  resp -->|"adds deny rules"| nacl
  nacl -.->|"blocks"| bots
```

In plain words:

1. Terraform creates the network, the servers, the IAM roles and the firewall rules.
2. Ansible hardens each server and installs what it needs. It connects through AWS Systems Manager, so no server has an SSH key or an admin port open to me.
3. One server leaves port 22 open on purpose. Nobody can log in, but bots try all day, and that gives me real attack data.
4. A Splunk forwarder sends the login log from AWS to a Splunk indexer in GCP, encrypted with TLS.
5. In Splunk, three scheduled alerts look for brute force, new local accounts and logins from unknown IPs.
6. A small Python service in AWS reads the list of attacking IPs from Splunk and blocks them in the network ACL for 24 hours. This last part is still running in dry-run mode.

![Splunk dashboard for the SSH sensor](lab4-splunk-detections/evidencia/Dashboard-top.png)

One week of the sensor: 1,381 login attempts from 18 IPs. The red "1" is me, logging in from an unknown IP to prove the alert fires.

## The steps

| Folder | What I built | What I learned |
| --- | --- | --- |
| [week1](week1/) | VPC with public and private subnets, by hand with the AWS CLI | A subnet is public because of its route and its public IP, nothing else |
| [week2](week2/README.md) | API in a container on EC2, behind a load balancer, with a private PostgreSQL database and an email alarm | I stopped the app on purpose. Expected a 503, got a 502, and found out why |
| [lab1-terraform](lab1-terraform/README.md) | Imported that hand-made network into Terraform, state in S3 with locking | Terraform only sees what is in its state. A rule added by hand is invisible to the plan |
| [lab2-ansible](lab2-ansible/README.md) | A hardening role applied over SSM, plus a read-only audit playbook | The second run must change nothing. Mine did not at first, twice |
| [lab3-splunk-uf](lab3-splunk-uf/README.md) | The SSH sensor and the log pipeline from AWS to Splunk in GCP, with my own CA for TLS | "Configured" and "listening" are different things |
| [lab4-splunk-detections](lab4-splunk-detections/README.md) | Three alerts and a dashboard, packaged as a Splunk app that lives in this repo | An alert that never fired proves nothing. I attacked my own server to test each one |
| [lab7-responder](lab7-responder/) | The service that turns the Splunk block list into AWS deny rules | In progress. It runs in dry-run mode today; enforcement test is next |

Labs 5 and 6 (Jenkins and a DevSecOps pipeline) are planned and not started.

## Things that went wrong

These taught me more than the parts that worked. The full notes are in [LEARNING-LOG.md](LEARNING-LOG.md).

- **A forgotten test instance.** I found an EC2 I had launched from the console and left running with SSH open. Its log had 1,534 login attempts in 14 days. That is why everything after it is built with Terraform and has no port 22 for admin access.
- **Logs stopped arriving in Splunk.** The forwarder was fine and the firewall was fine. The indexer disk was almost full, so Splunk had stopped listening. I grew the disks without reinstalling and no events were lost, because the forwarder waits for an acknowledgement before it moves on.
- **A playbook that was never "done".** My hardening role reported changes on every run. Two causes: another file was rewriting the same kernel setting, and a folder that lives in memory was gone after each reboot. I fixed both at the source and proved it with reboots.
- **Encryption I had not checked.** The config said TLS. I captured the traffic before and after anyway: 55 readable words in 30 seconds before, zero after.
- **An attack hidden by the clock.** Counting per fixed hour split one attack in two and kept it under the alert threshold. I changed the alert to overlapping windows.

## How I work in this repo

- Every change starts with a plan or a dry run (`terraform plan`, `ansible-playbook --check --diff`), and I read it before applying.
- After applying, I verify with something that only reads: an audit playbook, a search, a packet capture.
- Each lab has an `evidencia/` folder with the real output, including the runs that failed.
- No secrets in git. Keys, the CA private key, the Splunk license and my home IPs stay outside the repo.
- Least privilege. For example, the responder's AWS role can change the rules of one network ACL and no other, and its Splunk token can read one list and cannot run searches.
- When a lab is finished I destroy what costs money.

## Tools

Terraform, Ansible, AWS (VPC, EC2, ALB, RDS, IAM, Systems Manager, S3, CloudWatch, SNS), GCP Compute Engine, Splunk Enterprise and Universal Forwarder, Python, Bash, Docker.

## About me

I am Manfred Monge, a systems engineer from Costa Rica with 12 years in Linux administration, production support and security operations. More on my [GitHub profile](https://github.com/ManfredM10).
