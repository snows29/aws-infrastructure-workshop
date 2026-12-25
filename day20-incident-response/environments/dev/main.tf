data "aws_availability_zones" "available" { state = "available" }
data "aws_caller_identity" "current" {}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))

  # EC2 と Interface Endpoint を配置する AZ（先頭の AZ）
  web_az             = local.azs[0]
  private_cidr_by_az = zipmap(local.azs, var.private_subnet_cidrs)

  # S3 に置く Web コンテンツ（キー：ファイル名）
  site_objects = {
    "index.html" = "rehab-day20 content from s3\n"
    "health"     = "ok\n"
  }
}

# --- ネットワーク ---
module "vpc" {
  source          = "../../modules/vpc"
  name            = local.name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = zipmap(local.azs, var.public_subnet_cidrs)
  private_subnets = zipmap(local.azs, var.private_subnet_cidrs)
}

# NAT Gateway を使わず、S3 は Gateway Endpoint、SSM は Interface Endpoint で到達する
module "endpoints" {
  source = "../../modules/vpc-endpoints"

  name                = local.name
  vpc_id              = module.vpc.vpc_id
  enable_s3_gateway   = true
  route_table_ids     = [module.vpc.private_route_table_id]
  subnet_ids          = [module.vpc.private_subnet_ids[local.web_az]]
  allowed_cidr_blocks = [local.private_cidr_by_az[local.web_az]]
}

# --- S3（Web コンテンツ） ---
module "data_bucket" {
  source = "../../modules/s3-bucket"

  name          = "${local.name}-data-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_object" "site" {
  for_each = local.site_objects

  bucket       = module.data_bucket.bucket_id
  key          = "site/${each.key}"
  content      = each.value
  content_type = "text/plain"
}

# --- IAM（EC2 が S3 の site/ 配下のみ読めるポリシー） ---
module "web_s3_read_policy" {
  source = "../../modules/iam-policy"

  name = "${local.name}-web-s3-read"
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadSiteObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.data_bucket.bucket_arn}/site/*"]
      },
      {
        Sid      = "ListSitePrefix"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [module.data_bucket.bucket_arn]
        Condition = {
          StringLike = { "s3:prefix" = ["site/*"] }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "web_s3_read" {
  role       = module.web.role_name
  policy_arn = module.web_s3_read_policy.policy_arn
}

# --- EC2（Private Subnet。Public IP なし） ---
module "web" {
  source = "../../modules/ec2"

  name                        = "${local.name}-web"
  vpc_id                      = module.vpc.vpc_id
  subnet_id                   = module.vpc.private_subnet_ids[local.web_az]
  instance_type               = var.instance_type
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    bucket = module.data_bucket.bucket_id
    region = var.aws_region
  })

  # 起動時に、S3 Gateway Endpoint の経路と、S3 のオブジェクトが必要
  # （IAM ポリシーのアタッチは循環依存になるため、user_data の再試行で吸収する）
  depends_on = [module.endpoints, aws_s3_object.site]
}

# --- ALB ---
module "alb" {
  source = "../../modules/alb"

  name                  = local.name
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = values(module.vpc.public_subnet_ids)
  allowed_ingress_cidrs = var.allowed_ingress_cidrs
  listener_port         = 80
  target_port           = 80

  targets                   = { web = module.web.instance_id }
  target_security_group_ids = { web = module.web.security_group_id }

  health_check_path                = var.health_check_path
  health_check_interval_seconds    = var.health_check_interval_seconds
  health_check_timeout_seconds     = var.health_check_timeout_seconds
  health_check_healthy_threshold   = var.health_check_healthy_threshold
  health_check_unhealthy_threshold = var.health_check_unhealthy_threshold
  deregistration_delay_seconds     = var.deregistration_delay_seconds
  deletion_protection              = var.deletion_protection
}

# EC2 の SG：ALB の SG からの 80 番のみ許可
resource "aws_vpc_security_group_ingress_rule" "web_from_alb" {
  security_group_id            = module.web.security_group_id
  description                  = "HTTP from ALB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = module.alb.security_group_id
}

# --- 監視（CloudWatch Alarm + SNS） ---
module "alarm_topic" {
  source = "../../modules/sns"

  name                = "${local.name}-alarm"
  email_subscriptions = var.alarm_email_subscriptions
}

module "alarm_unhealthy_hosts" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name          = "${local.name}-unhealthy-hosts"
  alarm_description   = "ALB target group has unhealthy targets"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  dimensions          = { LoadBalancer = module.alb.alb_arn_suffix, TargetGroup = module.alb.target_group_arn_suffix }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [module.alarm_topic.topic_arn]
  ok_actions          = [module.alarm_topic.topic_arn]
}

module "alarm_elb_5xx" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name          = "${local.name}-elb-5xx"
  alarm_description   = "ALB itself returned 5xx responses"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  dimensions          = { LoadBalancer = module.alb.alb_arn_suffix }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [module.alarm_topic.topic_arn]
  ok_actions          = [module.alarm_topic.topic_arn]
}

module "alarm_ec2_status_check" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name          = "${local.name}-ec2-status-check"
  alarm_description   = "EC2 status check failed"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed"
  dimensions          = { InstanceId = module.web.instance_id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [module.alarm_topic.topic_arn]
  ok_actions          = [module.alarm_topic.topic_arn]
}