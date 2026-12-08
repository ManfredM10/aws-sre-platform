# Consultas de solo lectura: este lab NO administra la red del Lab 1

data "aws_caller_identity" "me" {} # el número de tu cuenta

data "aws_vpc" "lab" {
  tags = { Name = "sre-lab" }
}

data "aws_subnet" "pub_a" {
  vpc_id = data.aws_vpc.lab.id
  tags   = { Name = "pub-a" }
}

# La imagen oficial de Ubuntu 24.04 más reciente, publicada por Canonical en SSM
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}
