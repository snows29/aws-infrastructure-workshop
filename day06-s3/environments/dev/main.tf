data "aws_caller_identity" "current" {}

locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

module "s3" {
  source = "../../modules/s3-bucket"

  # バケット名はグローバルで一意にする必要があるため、アカウントIDを付与する
  name          = "${local.name}-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.force_destroy

  versioning_status   = var.versioning_status
  public_access_block = var.public_access_block

  enable_lifecycle           = var.enable_lifecycle
  lifecycle_prefix           = var.lifecycle_prefix
  transition_days            = var.transition_days
  expiration_days            = var.expiration_days
  noncurrent_expiration_days = var.noncurrent_expiration_days
}