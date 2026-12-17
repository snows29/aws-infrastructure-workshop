locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

module "lambda" {
  source = "../../modules/lambda"

  name                  = "${local.name}-worker"
  source_dir            = "${path.module}/src/worker"
  log_retention_in_days = var.log_retention_in_days

  environment_variables = {
    APP_ENV = local.environment
  }
}

module "state_machine" {
  source = "../../modules/state-machine"

  name = "${local.name}-workflow"

  # JSONata方式のASL。Terraformの変数は ${...} のみで差し込む
  definition = templatefile("${path.module}/state_machine.asl.json.tftpl", {
    worker_function_arn    = module.lambda.function_arn
    task_timeout_seconds   = var.task_timeout_seconds
    retry_interval_seconds = var.retry_interval_seconds
    retry_max_attempts     = var.retry_max_attempts
    retry_backoff_rate     = var.retry_backoff_rate
  })

  lambda_function_arns = [module.lambda.function_arn]
}