data "aws_availability_zones" "available" { state = "available" }

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))
  az_suffix   = { for az in local.azs : az => substr(az, -1, 1) }
}

module "vpc" {
  source          = "../../modules/vpc"
  name            = local.name
  vpc_cidr        = var.vpc_cidr
  public_subnets  = zipmap(local.azs, var.public_subnet_cidrs)
  private_subnets = zipmap(local.azs, var.private_subnet_cidrs)
}

# AZごとに1台（キー：AZ名）
module "web" {
  source   = "../../modules/ec2"
  for_each = toset(local.azs)

  name                        = "${local.name}-web-${local.az_suffix[each.key]}"
  vpc_id                      = module.vpc.vpc_id
  subnet_id                   = module.vpc.public_subnet_ids[each.key]
  instance_type               = var.instance_type
  associate_public_ip_address = true
  user_data                   = file("${path.module}/user_data.sh")
}

module "alb" {
  source = "../../modules/alb"

  name                  = local.name
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = values(module.vpc.public_subnet_ids)
  allowed_ingress_cidrs = var.allowed_ingress_cidrs
  listener_port         = 80
  target_port           = 80

  targets                   = { for az, m in module.web : az => m.instance_id }
  target_security_group_ids = { for az, m in module.web : az => m.security_group_id }

  health_check_path                = var.health_check_path
  health_check_interval_seconds    = var.health_check_interval_seconds
  health_check_timeout_seconds     = var.health_check_timeout_seconds
  health_check_healthy_threshold   = var.health_check_healthy_threshold
  health_check_unhealthy_threshold = var.health_check_unhealthy_threshold
  deregistration_delay_seconds     = var.deregistration_delay_seconds
  deletion_protection              = var.deletion_protection
  fixed_response_rules             = var.fixed_response_rules
}

# EC2のSG：ALBのSGからの80番のみ許可（送信元をCIDRではなくSGで指定）
resource "aws_vpc_security_group_ingress_rule" "web_from_alb" {
  for_each = module.web

  security_group_id            = each.value.security_group_id
  description                  = "HTTP from ALB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = module.alb.security_group_id
}