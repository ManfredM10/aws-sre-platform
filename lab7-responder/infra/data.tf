# Read-only lookups: the network belongs to Lab 1
data "aws_caller_identity" "me" {}
data "aws_region" "current" {}

data "aws_vpc" "lab" {
  tags = { Name = "sre-lab" }
}

data "aws_subnet" "pub_a" {
  vpc_id = data.aws_vpc.lab.id
  tags   = { Name = "pub-a" }
}

# The NACL that protects the sensor's subnet. The responder adds DENY rules here.
data "aws_network_acls" "sensor_subnet" {
  vpc_id = data.aws_vpc.lab.id
  filter {
    name   = "association.subnet-id"
    values = [data.aws_subnet.pub_a.id]
  }
}

data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

locals {
  nacl_id  = one(data.aws_network_acls.sensor_subnet.ids)
  nacl_arn = "arn:aws:ec2:${data.aws_region.current.region}:${data.aws_caller_identity.me.account_id}:network-acl/${local.nacl_id}"
}
