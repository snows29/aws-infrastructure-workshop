data "aws_caller_identity" "current" {}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  account_id  = data.aws_caller_identity.current.account_id

  # バケット名はグローバルで一意にする必要があるため、アカウントIDを付与する
  bucket_name = "${local.name}-${local.account_id}"
}

module "kms" {
  source = "../../modules/kms-key"

  name = local.name
}

module "access_role" {
  source = "../../modules/s3-access-role"

  name                   = local.name
  trusted_principal_arns = ["arn:aws:iam::${local.account_id}:root"]

  # バケットとロールの循環依存を避けるため、モジュールの出力ではなく名前からARNを組み立てる
  bucket_arn       = "arn:aws:s3:::${local.bucket_name}"
  kms_key_arn      = module.kms.key_arn
  grant_kms_access = var.grant_kms_access
}

module "s3" {
  source = "../../modules/s3-bucket"

  name          = local.bucket_name
  force_destroy = var.force_destroy

  # Day 7の対象外のため、Lifecycleは作成しない
  enable_lifecycle = false

  sse_algorithm = var.sse_algorithm
  kms_key_arn   = var.sse_algorithm == "aws:kms" ? module.kms.key_arn : null

  enforce_tls         = var.enforce_tls
  deny_principal_arns = var.deny_test_role ? [module.access_role.role_arn] : []
}