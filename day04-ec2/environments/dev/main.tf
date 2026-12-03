data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))
}

module "vpc" {
  source = "../../modules/vpc"

  name     = local.name
  vpc_cidr = var.vpc_cidr

  public_subnets  = zipmap(local.azs, var.public_subnet_cidrs)
  private_subnets = zipmap(local.azs, var.private_subnet_cidrs)
}

module "ec2" {
  source = "../../modules/ec2"

  name          = local.name
  vpc_id        = module.vpc.vpc_id
  subnet_id     = module.vpc.public_subnet_ids[local.azs[0]]
  instance_type = var.instance_type
}