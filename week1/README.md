# Week 1 commands (summary)
1. `aws ec2 create-vpc` + `modify-vpc-attribute --enable-dns-hostnames`
2. 4 × `create-subnet` (2 AZs), `modify-subnet-attribute --map-public-ip-on-launch` on public ones
3. `create-internet-gateway` + `attach-internet-gateway`
4. `create-route-table`, `create-route 0.0.0.0/0 → IGW`, `associate-route-table` (public only)
5. `create-security-group` + `authorize-security-group-ingress`
6. 2 × `run-instances` with user-data connectivity test, read via `get-console-output`, then `terminate-instances`
Next week this becomes Terraform.
## Week 1 — Network foundation (us-east-2)

~~~
                 Internet
                    |
             [ Internet Gateway ]
+-------------------+----------------------------+
| VPC sre-lab 10.0.0.0/16                         |
|  us-east-2a                 us-east-2b          |
|  pub-a  10.0.1.0/24         pub-b  10.0.2.0/24  |  <- route 0.0.0.0/0 -> IGW
|  priv-a 10.0.11.0/24        priv-b 10.0.12.0/24 |  <- local route only
+-------------------------------------------------+
SG sre-lab-web: 80/443 from anywhere, 22 from admin IP only
~~~

**Experiment:** one instance per subnet type tried to reach the internet at boot.
Result: public -> OK, private -> FAIL. Confirms that internet egress requires both
a route to the IGW and a public IP.

**Lessons:** IAM roles over long-lived keys; SG is stateful, NACL is not;
an explicit Deny in an SCP overrides AdministratorAccess (diagnosed a region-restriction SCP).

