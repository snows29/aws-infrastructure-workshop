data "aws_availability_zones" "available" { state = "available" }
data "aws_default_tags" "current" {}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))
}

module "vpc" {
  source          = "../../modules/vpc"
  name            = local.name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = zipmap(local.azs, var.public_subnet_cidrs)
  private_subnets = zipmap(local.azs, var.private_subnet_cidrs)
}

module "alb" {
  source = "../../modules/alb"

  name                  = local.name
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = values(module.vpc.public_subnet_ids)
  allowed_ingress_cidrs = var.allowed_ingress_cidrs
  listener_port         = 80
  target_port           = 80

  # ターゲットの登録は ASG が行う（targets は指定しない）
  target_security_group_ids = { web = module.web.security_group_id }

  health_check_path                = var.health_check_path
  health_check_interval_seconds    = var.health_check_interval_seconds
  health_check_timeout_seconds     = var.health_check_timeout_seconds
  health_check_healthy_threshold   = var.health_check_healthy_threshold
  health_check_unhealthy_threshold = var.health_check_unhealthy_threshold
  deregistration_delay_seconds     = var.deregistration_delay_seconds
  deletion_protection              = var.deletion_protection
}

module "web" {
  source = "../../modules/autoscaling"

  name          = "${local.name}-web"
  vpc_id        = module.vpc.vpc_id
  subnet_ids    = values(module.vpc.public_subnet_ids)
  instance_type = var.instance_type
  user_data     = file("${path.module}/user_data.sh")

  enable_detailed_monitoring = var.enable_detailed_monitoring

  min_size         = var.min_size
  max_size         = var.max_size
  desired_capacity = var.desired_capacity

  target_group_arns                 = [module.alb.target_group_arn]
  health_check_type                 = "ELB" # ALBの異常でインスタンスを置換するため
  health_check_grace_period_seconds = var.health_check_grace_period_seconds
  default_instance_warmup_seconds   = var.default_instance_warmup_seconds

  tags = data.aws_default_tags.current.tags
}

# ALBのSGからの80番のみ許可（送信元をCIDRではなくSGで指定）
resource "aws_vpc_security_group_ingress_rule" "web_from_alb" {
  security_group_id            = module.web.security_group_id
  description                  = "HTTP from ALB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = module.alb.security_group_id
}

# --- スケーリング用アラーム（詳細モニタリング前提の1分間隔） ---
module "alarm_scale_out" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name          = "${local.name}-cpu-high"
  alarm_description   = "ASG average CPU is high: scale out"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = module.web.asg_name }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = var.scale_out_cpu_threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [module.web.scale_out_policy_arn]
}

module "alarm_scale_in" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name          = "${local.name}-cpu-low"
  alarm_description   = "ASG average CPU is low: scale in"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { AutoScalingGroupName = module.web.asg_name }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  threshold           = var.scale_in_cpu_threshold
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = [module.web.scale_in_policy_arn]
}