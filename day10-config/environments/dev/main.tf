data "aws_caller_identity" "current" {}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
  account_id  = data.aws_caller_identity.current.account_id
}

# AWS Configの配信先バケット
module "delivery_bucket" {
  source = "../../modules/s3-bucket"

  # バケット名はグローバルで一意にする必要があるため、アカウントIDを付与する
  name             = "${local.name}-config-${local.account_id}"
  force_destroy    = var.force_destroy
  enable_lifecycle = false
}

# 設定変更の検出対象のバケット（Versioning有効、TLS必須のバケットポリシーあり）
module "target_bucket" {
  source = "../../modules/s3-bucket"

  name             = "${local.name}-target-${local.account_id}"
  force_destroy    = var.force_destroy
  enable_lifecycle = false
}

module "config" {
  source = "../../modules/config"

  name                 = local.name
  delivery_bucket_name = module.delivery_bucket.bucket_id
  resource_types       = var.config_resource_types

  # ルールの評価は、対象バケット1つに絞る
  rules = {
    s3-versioning-enabled = {
      source_identifier        = "S3_BUCKET_VERSIONING_ENABLED"
      compliance_resource_type = "AWS::S3::Bucket"
      compliance_resource_id   = module.target_bucket.bucket_id
    }
    s3-ssl-requests-only = {
      source_identifier        = "S3_BUCKET_SSL_REQUESTS_ONLY"
      compliance_resource_type = "AWS::S3::Bucket"
      compliance_resource_id   = module.target_bucket.bucket_id
    }
  }
}