locals {
  ssm_core_policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# --- AMI ---
data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter_name
}

# --- IAM Role / Instance Profile ---
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-ssm-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.this.name
  policy_arn = local.ssm_core_policy_arn
}

resource "aws_iam_instance_profile" "this" {
  name = "${var.name}-ssm-profile"
  role = aws_iam_role.this.name

  tags = var.tags
}

# --- Security Group（インバウンドなし、アウトバウンドはHTTPSのみ） ---
resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "SSM managed instance: no inbound, HTTPS outbound only"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-sg" })
}

resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.this.id
  description       = "HTTPS to SSM endpoints"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# --- EC2 ---
resource "aws_instance" "this" {
  ami                         = data.aws_ssm_parameter.ami.insecure_value
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = var.associate_public_ip_address
  user_data                   = var.user_data
  user_data_replace_on_change = var.user_data_replace_on_change

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2のみ
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = merge(var.tags, { Name = "${var.name}-ec2" })

  # ポリシーのアタッチ後に起動し、SSM登録を安定させる
  depends_on = [aws_iam_role_policy_attachment.ssm_core]
}