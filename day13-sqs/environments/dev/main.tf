locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

module "sqs" {
  source = "../../modules/sqs-queue"

  name                          = "${local.name}-jobs"
  visibility_timeout_seconds    = var.visibility_timeout_seconds
  message_retention_seconds     = var.message_retention_seconds
  dlq_message_retention_seconds = var.dlq_message_retention_seconds
  max_receive_count             = var.max_receive_count
}

# 実行ロールに付与するSQSの受信権限（このキューのみ）
data "aws_iam_policy_document" "consume" {
  statement {
    sid     = "ConsumeFromQueue"
    effect  = "Allow"
    actions = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    resources = [
      module.sqs.queue_arn,
    ]
  }
}

module "lambda" {
  source = "../../modules/lambda"

  name                  = "${local.name}-consumer"
  source_dir            = "${path.module}/src/consumer"
  timeout               = var.lambda_timeout
  log_retention_in_days = var.log_retention_in_days

  enable_extra_policy = var.grant_sqs_permission
  extra_policy_json   = data.aws_iam_policy_document.consume.json

  environment_variables = {
    APP_ENV      = local.environment
    FAIL_ENABLED = tostring(var.fail_enabled)
  }
}

module "trigger" {
  source = "../../modules/sqs-trigger"

  name          = "${local.name}-consumer"
  function_name = module.lambda.function_name
  queue_arn     = module.sqs.queue_arn
  batch_size    = var.batch_size
  enabled       = var.trigger_enabled

  # ESMの作成時にLambdaが実行ロールのSQS権限を検証するため、権限付与後に作成する
  depends_on = [module.lambda]
}