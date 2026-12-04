data "aws_availability_zones" "available" {
  state = "available"
}

# --- Endpoint Policy ---
data "aws_iam_policy_document" "s3_full" {
  statement {
    sid       = "AllowAll"
    effect    = "Allow"
    actions   = ["*"]
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

data "aws_iam_policy_document" "s3_al2023_repo_only" {
  statement {
    sid       = "AllowAL2023Repository"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::al2023-repos-${var.aws_region}-de612dc2/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

data "aws_iam_policy_document" "s3_deny_all" {
  statement {
    sid       = "DenyAll"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))

  s3_endpoint_policies = {
    full             = data.aws_iam_policy_document.s3_full.json
    al2023_repo_only = data.aws_iam_policy_document.s3_al2023_repo_only.json
    deny_all         = data.aws_iam_policy_document.s3_deny_all.json
  }
}

module "vpc" {
  source = "../../modules/vpc"

  name     = local.name
  vpc_cidr = var.vpc_cidr

  public_subnets  = zipmap(local.azs, var.public_subnet_cidrs)
  private_subnets = zipmap(local.azs, var.private_subnet_cidrs)
}

# EC2はPrivate Subnetに配置（Public IPなし、インターネット経路なし）
module "ec2" {
  source = "../../modules/ec2"

  name                        = local.name
  vpc_id                      = module.vpc.vpc_id
  subnet_id                   = module.vpc.private_subnet_ids[local.azs[0]]
  instance_type               = var.instance_type
  associate_public_ip_address = false
}

module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  name   = local.name
  vpc_id = module.vpc.vpc_id

  enable_s3_gateway  = var.enable_s3_gateway
  route_table_ids    = [module.vpc.private_route_table_id]
  s3_endpoint_policy = local.s3_endpoint_policies[var.s3_endpoint_policy_mode]

  interface_services  = var.interface_services
  subnet_ids          = [module.vpc.private_subnet_ids[local.azs[0]]]
  allowed_cidr_blocks = toset([var.vpc_cidr])
  private_dns_enabled = var.endpoint_private_dns_enabled
}