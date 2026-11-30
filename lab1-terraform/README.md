# Lab 1 — Terraform: adopting hand-built infrastructure as code

The Week 1 network (VPC, 4 subnets, IGW, public route table and its associations) was created by hand with the AWS CLI.
This lab brings it under Terraform **without recreating anything**, using config-driven `import` blocks.

## Setup
- Remote state in S3 (`tfstate-224796772664-use2`): versioning on, SSE (AES256), public access blocked,
  native locking with `use_lockfile = true` (Terraform >= 1.10, no DynamoDB table).
- AWS provider `~> 6.0`, pinned in `.terraform.lock.hcl`.
- Subnets defined once as a map variable and created with `for_each`; public subnets derived with a `locals` filter.

## Results ([evidencia/](evidencia/))
| Step | Outcome |
|---|---|
| `terraform plan` with 9 import blocks | `9 to import, 0 to add, 0 to change, 0 to destroy` |
| `terraform apply tfplan` (saved plan) | `9 imported, 0 added, 0 changed, 0 destroyed` |
| `terraform plan` after import | `No changes` |
| Drift test: subnet tag changed outside Terraform | Detected as in-place update, reverted by `apply` |

## Why it matters
Most real environments start as click-ops. Importing them, proving `No changes`, and then managing every change
through code (plan → review → apply) is the safe path to IaC without downtime.

## Part 3 — Security groups
- **Cleanup first:** `sre-lab-web` (Week 1 test SG, SSH open to the admin's home IP) was verified unused
  (0 network interfaces, 0 references) and deleted instead of adopted — less attack surface, no IP in a public repo.
- **Adopted 3 SGs + 6 rules** with the current `aws_vpc_security_group_ingress_rule` / `egress_rule` resources
  (one resource per rule, no inline rules). Rule IDs were looked up from the AWS API, not typed by hand.
- The trust chain is now expressed with references (`referenced_security_group_id = aws_security_group.alb.id`).
- The default allow-all egress rule AWS creates silently is now **explicit in code**.
- Result: `9 to import, 0 to change, 0 to destroy` → `No changes`. State now tracks 18 resources.

## Finding — what Terraform does not see
A port 22 rule open to `0.0.0.0/0` was added to `sre-db` by hand: `terraform plan` reported **No changes**,
because unmanaged resources are invisible to it (closed seconds later). IaC detects drift only on what it manages,
so it must be paired with **prevention** (IAM/SCP denying manual SG changes outside the pipeline role) and
**detection** (AWS Config `restricted-ssh`, Security Hub).
