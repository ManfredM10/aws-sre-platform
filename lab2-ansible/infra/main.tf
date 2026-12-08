# ── El buzón: Ansible deja aquí los archivos que la casa debe recoger ──────────
resource "aws_s3_bucket" "ansible" {
  bucket        = "ansible-ssm-${data.aws_caller_identity.me.account_id}-use2"
  force_destroy = true # al destruir el lab, borra también lo que quede adentro
}

resource "aws_s3_bucket_public_access_block" "ansible" {
  bucket                  = aws_s3_bucket.ansible.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── El gafete de la casa (rol IAM) ───────────────────────────────────────────
resource "aws_iam_role" "node" {
  name = "lab2-ansible-node"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" } # solo una EC2 puede ponerse este gafete
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" # registrarse en la central SSM
}

resource "aws_iam_role_policy" "bucket" {
  name = "ansible-transfer-bucket"
  role = aws_iam_role.node.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { # leer y escribir SOLO en el buzón de este lab (mínimo privilegio)
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.ansible.arn}/*"
      },
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.ansible.arn
      }
    ]
  })
}

resource "aws_iam_instance_profile" "node" { # el portagafete
  name = "lab2-ansible-node"
  role = aws_iam_role.node.name
}

# ── El guardia: ninguna puerta de entrada ────────────────────────────────────
resource "aws_security_group" "node" {
  name        = "lab2-hardening-node"
  description = "lab2: sin entrada, solo salida para SSM y apt"
  vpc_id      = data.aws_vpc.lab.id
}

resource "aws_vpc_security_group_egress_rule" "node_all_out" {
  security_group_id = aws_security_group.node.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ── La casa ─────────────────────────────────────────────────────────────────
resource "aws_instance" "node" {
  ami                         = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type               = "t3.micro"
  subnet_id                   = data.aws_subnet.pub_a.id
  vpc_security_group_ids      = [aws_security_group.node.id]
  iam_instance_profile        = aws_iam_instance_profile.node.name
  associate_public_ip_address = true # sin NAT, la salida a internet (SSM, apt) va por el portón

  metadata_options {
    http_tokens   = "required" # IMDSv2 obligatorio
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "lab2-hardening" }

  lifecycle {
    ignore_changes = [ami] # una imagen nueva de Ubuntu no debe reemplazar la casa
  }
}
