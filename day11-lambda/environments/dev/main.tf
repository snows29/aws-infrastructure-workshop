locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

# 実行権限の検証用ポリシー（enable_s3_list_permission = true のときのみ使用）
data "aws_iam_policy_document" "s3_list" {
  statement {
    sid       = "ListBuckets"
    effect    = "Allow"
    actions   = ["s3:ListAllMyBuckets"]
    resources = ["*"]
  }
}

module "lambda" {
  source = "../../modules/lambda"

  name                  = "${local.name}-hello"
  source_dir            = "${path.module}/src/hello"
  timeout               = var.timeout
  memory_size           = var.memory_size
  log_retention_in_days = var.log_retention_in_days
  extra_policy_json     = var.enable_s3_list_permission ? data.aws_iam_policy_document.s3_list.json : null

  environment_variables = {
    APP_ENV  = local.environment
    GREETING = var.greeting
  }
}