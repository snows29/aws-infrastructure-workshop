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

# --- Security Group（全インスタンス共通。インバウンドは呼び出し側でルールを追加する） ---
resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "ASG instances: HTTPS outbound only, inbound rules are added by the caller"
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

# --- Launch Template ---
resource "aws_launch_template" "this" {
  name                   = "${var.name}-lt"
  image_id               = data.aws_ssm_parameter.ami.insecure_value
  instance_type          = var.instance_type
  update_default_version = true
  user_data              = var.user_data == null ? null : base64encode(var.user_data)

  iam_instance_profile {
    name = aws_iam_instance_profile.this.name
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2のみ
  }

  monitoring {
    enabled = var.enable_detailed_monitoring
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_type           = "gp3"
      volume_size           = 8
      encrypted             = true
      delete_on_termination = true
    }
  }

  # SGはネットワークインターフェース側に指定する（vpc_security_group_ids とは併用できない）
  network_interfaces {
    associate_public_ip_address = var.associate_public_ip_address
    security_groups             = [aws_security_group.this.id]
    delete_on_termination       = true
  }

  # ASGが起動するインスタンスには、プロバイダーの default_tags が付かないため、ここで付与する
  tag_specifications {
    resource_type = "instance"
    tags          = merge(var.tags, { Name = var.name })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(var.tags, { Name = var.name })
  }

  tags = merge(var.tags, { Name = "${var.name}-lt" })
}

# --- Auto Scaling Group ---
resource "aws_autoscaling_group" "this" {
  name                      = "${var.name}-asg"
  min_size                  = var.min_size
  max_size                  = var.max_size
  desired_capacity          = var.desired_capacity
  vpc_zone_identifier       = var.subnet_ids
  target_group_arns         = var.target_group_arns
  health_check_type         = var.health_check_type
  health_check_grace_period = var.health_check_grace_period_seconds
  default_instance_warmup   = var.default_instance_warmup_seconds

  launch_template {
    id      = aws_launch_template.this.id
    version = aws_launch_template.this.latest_version
  }

  # ポリシーのアタッチ後に起動し、SSM登録を安定させる
  depends_on = [aws_iam_role_policy_attachment.ssm_core]

  lifecycle {
    # スケーリングで台数が変わるため、作成後の desired_capacity の差分は無視する
    ignore_changes = [desired_capacity]

    precondition {
      condition     = var.min_size <= var.max_size
      error_message = "min_size は max_size 以下にすること。"
    }

    precondition {
      condition     = var.health_check_type != "ELB" || length(var.target_group_arns) > 0
      error_message = "health_check_type が ELB の場合、target_group_arns を1つ以上指定すること。"
    }
  }
}

# --- Scaling Policy（ステップスケーリング。アラームは呼び出し側で作成する） ---
resource "aws_autoscaling_policy" "scale_out" {
  name                    = "${var.name}-scale-out"
  autoscaling_group_name  = aws_autoscaling_group.this.name
  policy_type             = "StepScaling"
  adjustment_type         = "ChangeInCapacity"
  metric_aggregation_type = "Average"

  # 閾値以上の場合（閾値からの超過分が 0 以上）に台数を増やす
  step_adjustment {
    metric_interval_lower_bound = 0
    scaling_adjustment          = var.scale_out_adjustment
  }
}

resource "aws_autoscaling_policy" "scale_in" {
  name                    = "${var.name}-scale-in"
  autoscaling_group_name  = aws_autoscaling_group.this.name
  policy_type             = "StepScaling"
  adjustment_type         = "ChangeInCapacity"
  metric_aggregation_type = "Average"

  # 閾値を下回る場合（閾値からの超過分が 0 未満）に台数を減らす
  step_adjustment {
    metric_interval_upper_bound = 0
    scaling_adjustment          = -var.scale_in_adjustment
  }
}