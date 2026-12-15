locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

module "lambda" {
  source = "../../modules/lambda"

  name                  = "${local.name}-job"
  source_dir            = "${path.module}/src/job"
  log_retention_in_days = var.log_retention_in_days

  environment_variables = {
    APP_ENV = local.environment
  }
}

module "scheduler" {
  source = "../../modules/scheduler"

  name                         = "${local.name}-job"
  target_function_arn          = module.lambda.function_arn
  schedule_expression          = var.schedule_expression
  schedule_expression_timezone = var.schedule_timezone
  state                        = var.schedule_state
  maximum_retry_attempts       = var.maximum_retry_attempts
  grant_invoke_permission      = var.grant_invoke_permission

  # コンテキスト属性（<aws.scheduler.*>）はScheduler側で置換される。
  # jsonencode は < > を \u003c \u003e にエスケープするため使わず、文字列で書く。
  input_json = trimspace(<<-EOT
    {"action":"${var.schedule_action}","scheduled_time":"<aws.scheduler.scheduled-time>","schedule_arn":"<aws.scheduler.schedule-arn>","execution_id":"<aws.scheduler.execution-id>","attempt":"<aws.scheduler.attempt-number>"}
  EOT
  )
}