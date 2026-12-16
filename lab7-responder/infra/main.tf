# ── Ansible file transfer bucket (SSM) ──────────────────────────────────────
resource "aws_s3_bucket" "ansible" {
  bucket        = "lab7-ansible-ssm-${data.aws_caller_identity.me.account_id}-use2"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "ansible" {
  bucket                  = aws_s3_bucket.ansible.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── Kill switch: "false" = dry-run (only logs), "true" = really blocks ─────
# The Splunk token (/lab7/splunk_token) is NOT created here on purpose:
# anything Terraform creates ends up in the state file.
resource "aws_ssm_parameter" "enforce" {
  name  = "/lab7/enforce"
  type  = "String"
  value = "false"

  lifecycle {
    ignore_changes = [value] # flipped by hand during tests, Terraform must not undo it
  }
}

# ── IAM: what the responder can do, and nothing else ────────────────────────
resource "aws_iam_role" "responder" {
  name = "lab7-responder"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.responder.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "responder" {
  name = "lab7-responder"
  role = aws_iam_role.responder.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EditOnlyTheSensorNacl"
        Effect   = "Allow"
        Action   = ["ec2:CreateNetworkAclEntry", "ec2:DeleteNetworkAclEntry", "ec2:ReplaceNetworkAclEntry"]
        Resource = local.nacl_arn
      },
      {
        Sid      = "ReadNacls"
        Effect   = "Allow"
        Action   = "ec2:DescribeNetworkAcls"
        Resource = "*" # Describe calls don't support resource-level permissions
      },
      {
        Sid      = "ReadOwnParameters"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParameters"]
        Resource = "arn:aws:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.me.account_id}:parameter/lab7/*"
      },
      {
        Sid      = "AnsibleBucketObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.ansible.arn}/*"
      },
      {
        Sid      = "AnsibleBucketList"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.ansible.arn
      }
    ]
  })
}

resource "aws_iam_instance_profile" "responder" {
  name = "lab7-responder"
  role = aws_iam_role.responder.name
}

# ── No inbound at all; outbound for SSM, apt, AWS API and Splunk :8089 ──────
resource "aws_security_group" "responder" {
  name        = "lab7-responder"
  description = "lab7: no inbound. Outbound only."
  vpc_id      = data.aws_vpc.lab.id
}

resource "aws_vpc_security_group_egress_rule" "all_out" {
  security_group_id = aws_security_group.responder.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ── The responder ──────────────────────────────────────────────────────────
resource "aws_instance" "responder" {
  ami                         = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type               = "t3.micro"
  subnet_id                   = data.aws_subnet.pub_a.id
  vpc_security_group_ids      = [aws_security_group.responder.id]
  iam_instance_profile        = aws_iam_instance_profile.responder.name
  associate_public_ip_address = true

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "lab7-responder" }

  lifecycle {
    ignore_changes = [ami]
  }
}

# Fixed IP: GCP will only allow Splunk's REST port (8089) from this address
resource "aws_eip" "responder" {
  domain   = "vpc"
  instance = aws_instance.responder.id
  tags     = { Name = "lab7-responder" }
}
