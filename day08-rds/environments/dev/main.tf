data "aws_availability_zones" "available" { state = "available" }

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

# EC2はPublic Subnetに置く（SSMはインターネット経由。Interface Endpointの時間課金を避ける）
module "ec2" {
  source        = "../../modules/ec2"
  name          = local.name
  vpc_id        = module.vpc.vpc_id
  subnet_id     = module.vpc.public_subnet_ids[local.azs[0]]
  instance_type = var.instance_type
}

module "rds" {
  source = "../../modules/rds"

  name       = local.name
  vpc_id     = module.vpc.vpc_id
  subnet_ids = values(module.vpc.private_subnet_ids)

  allowed_security_groups = var.enable_rds_ingress ? { ec2 = module.ec2.security_group_id } : {}

  engine_version          = var.db_engine_version
  instance_class          = var.db_instance_class
  allocated_storage       = var.db_allocated_storage
  backup_retention_period = var.db_backup_retention_period
  apply_immediately       = var.db_apply_immediately
  deletion_protection     = var.db_deletion_protection
  skip_final_snapshot     = var.db_skip_final_snapshot
  parameters              = var.db_parameters
}

# EC2のSecurity Groupは443のみ許可のため、RDSへの5432をegressに追加する
resource "aws_vpc_security_group_egress_rule" "ec2_to_rds" {
  count = var.enable_ec2_egress ? 1 : 0

  security_group_id            = module.ec2.security_group_id
  referenced_security_group_id = module.rds.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL to RDS"
}

# 検証のため、EC2がRDSのマスターシークレットだけを読めるようにする
data "aws_iam_policy_document" "read_db_secret" {
  statement {
    sid       = "ReadDbMasterSecret"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [module.rds.master_user_secret_arn]
  }
}

resource "aws_iam_role_policy" "read_db_secret" {
  name   = "read-db-master-secret"
  role   = module.ec2.role_name
  policy = data.aws_iam_policy_document.read_db_secret.json
}