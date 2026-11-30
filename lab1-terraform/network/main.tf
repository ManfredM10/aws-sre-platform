# El muro  (Semana 1: aws ec2 create-vpc + modify-vpc-attribute)
resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "sre-lab" }
}

# Las cuatro calles, con una sola receta  (Semana 1: 4 x create-subnet)
resource "aws_subnet" "this" {
  for_each                = var.subnets
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.public # número en la fachada solo en las públicas
  tags                    = { Name = each.key }
}

# El portón  (Semana 1: create-internet-gateway + attach-internet-gateway)
resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "sre-lab-igw" }
}

# El letrero "al mundo -> portón"  (Semana 1: create-route-table + create-route)
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }
  tags = { Name = "sre-lab-public" }
}

# Solo las calles públicas (un filtro sobre la lista)
locals {
  public_subnets = { for name, s in var.subnets : name => s if s.public }
}

# Colgar el letrero en cada calle pública  (Semana 1: associate-route-table x2)
resource "aws_route_table_association" "public" {
  for_each       = local.public_subnets
  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = aws_route_table.public.id
}
