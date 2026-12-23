data "aws_availability_zones" "available" { state = "available" }
data "aws_caller_identity" "current" {}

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

module "web_sg" {
  source = "../../modules/security-group"

  name   = "${local.name}-web"
  vpc_id = module.vpc.vpc_id

  ingress_rules = {
    https = {
      description = "https-from-vpc"
      ip_protocol = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = var.vpc_cidr
    }
    http = {
      description = "http-from-vpc"
      ip_protocol = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_ipv4   = var.vpc_cidr
    }
  }
}

module "data_bucket" {
  source = "../../modules/s3-bucket"

  name          = "${local.name}-data-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

module "s3_read_policy" {
  source = "../../modules/iam-policy"

  name = "${local.name}-s3-read"
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = var.iam_policy_actions
        Resource = [
          module.data_bucket.bucket_arn,
          "${module.data_bucket.bucket_arn}/*",
        ]
      }
    ]
  })
}