# Consultas de solo lectura: la red es del Lab 1
data "aws_caller_identity" "me" {}

data "aws_vpc" "lab" {
  tags = { Name = "sre-lab" }
}

data "aws_subnet" "pub_a" {
  vpc_id = data.aws_vpc.lab.id
  tags   = { Name = "pub-a" }
}

data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}
