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
