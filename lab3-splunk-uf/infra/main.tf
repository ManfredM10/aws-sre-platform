# ── El buzón de Ansible (transporte de archivos por SSM) ─────────────────────
resource "aws_s3_bucket" "ansible" {
  bucket        = "ansible-ssm-${data.aws_caller_identity.me.account_id}-use2"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "ansible" {
  bucket                  = aws_s3_bucket.ansible.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── El gafete del sensor (rol IAM) ───────────────────────────────────────────
resource "aws_iam_role" "sensor" {
  name = "lab3-sensor"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.sensor.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "bucket" {
  name = "ansible-transfer-bucket"
  role = aws_iam_role.sensor.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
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

resource "aws_iam_instance_profile" "sensor" {
  name = "lab3-sensor"
  role = aws_iam_role.sensor.name
}

# ── El guardia: SOLO el 22 abierto, a propósito (imán de ataques) ────────────
resource "aws_security_group" "sensor" {
  name        = "lab3-sensor"
  description = "lab3: SSH abierto a proposito (sin llaves) para registrar ataques reales"
  vpc_id      = data.aws_vpc.lab.id
}

resource "aws_vpc_security_group_ingress_rule" "ssh_world" {
  security_group_id = aws_security_group.sensor.id
  description       = "Honeypot: bots de internet intentan entrar; nadie tiene llave"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "all_out" {
  security_group_id = aws_security_group.sensor.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ── El sensor ────────────────────────────────────────────────────────────────
resource "aws_instance" "sensor" {
  ami                         = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type               = "t3.micro"
  subnet_id                   = data.aws_subnet.pub_a.id
  vpc_security_group_ids      = [aws_security_group.sensor.id]
  iam_instance_profile        = aws_iam_instance_profile.sensor.name
  associate_public_ip_address = true
  # Sin key_name: no existe ninguna llave SSH para esta máquina

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "lab3-sensor" }

  lifecycle {
    ignore_changes = [ami]
  }
}

# ── La dirección fija: GCP solo dejará entrar al 9997 desde esta IP ─────────
resource "aws_eip" "sensor" {
  domain   = "vpc"
  instance = aws_instance.sensor.id
  tags     = { Name = "lab3-sensor" }
}
