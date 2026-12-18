locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

# --- SQS（キュー + DLQ） ---
module "sqs" {
  source = "../../modules/sqs-queue"

  name                          = "${local.name}-requests"
  visibility_timeout_seconds    = var.visibility_timeout_seconds
  message_retention_seconds     = var.message_retention_seconds
  dlq_message_retention_seconds = var.dlq_message_retention_seconds
  max_receive_count             = var.max_receive_count
}

# --- Lambda C（補助リソース）: Step FunctionsのTaskから呼ばれるワーカー ---
module "lambda_worker" {
  source = "../../modules/lambda"

  name                  = "${local.name}-worker"
  source_dir            = "${path.module}/src/worker"
  log_retention_in_days = var.log_retention_in_days

  environment_variables = {
    APP_ENV = local.environment
  }
}

# --- Step Functions（JSONata。Day 14 の定義を流用） ---
module "state_machine" {
  source = "../../modules/state-machine"

  name = "${local.name}-workflow"

  definition = templatefile("${path.module}/state_machine.asl.json.tftpl", {
    worker_function_arn    = module.lambda_worker.function_arn
    task_timeout_seconds   = var.task_timeout_seconds
    retry_interval_seconds = var.retry_interval_seconds
    retry_max_attempts     = var.retry_max_attempts
    retry_backoff_rate     = var.retry_backoff_rate
  })

  lambda_function_arns = [module.lambda_worker.function_arn]
}

# --- Lambda A（producer）: 処理要求を生成してSQSへ送信する ---
data "aws_iam_policy_document" "producer" {
  statement {
    sid       = "SendToQueue"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [module.sqs.queue_arn]
  }
}

module "lambda_producer" {
  source = "../../modules/lambda"

  name                  = "${local.name}-producer"
  source_dir            = "${path.module}/src/producer"
  log_retention_in_days = var.log_retention_in_days

  enable_extra_policy = true
  extra_policy_json   = data.aws_iam_policy_document.producer.json

  environment_variables = {
    APP_ENV   = local.environment
    QUEUE_URL = module.sqs.queue_url
  }
}

# --- Lambda B（consumer）: SQSのメッセージを消費してStep Functionsを起動する ---
data "aws_iam_policy_document" "consumer" {
  statement {
    sid       = "ConsumeFromQueue"
    effect    = "Allow"
    actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    resources = [module.sqs.queue_arn]
  }

  statement {
    sid       = "StartWorkflow"
    effect    = "Allow"
    actions   = ["states:StartExecution"]
    resources = [module.state_machine.state_machine_arn]
  }
}

module "lambda_consumer" {
  source = "../../modules/lambda"

  name                  = "${local.name}-consumer"
  source_dir            = "${path.module}/src/consumer"
  log_retention_in_days = var.log_retention_in_days

  enable_extra_policy = true
  extra_policy_json   = data.aws_iam_policy_document.consumer.json

  environment_variables = {
    APP_ENV              = local.environment
    STATE_MACHINE_ARN    = module.state_machine.state_machine_arn
    DUPLICATE_AS_SUCCESS = tostring(var.duplicate_as_success)
  }
}

# --- Event Source Mapping（SQS → Lambda B） ---
module "trigger" {
  source = "../../modules/sqs-trigger"

  name          = "${local.name}-consumer"
  function_name = module.lambda_consumer.function_name
  queue_arn     = module.sqs.queue_arn
  batch_size    = 1

  # ESMの作成時にLambdaが実行ロールのSQS権限を検証するため、権限付与後に作成する
  depends_on = [module.lambda_consumer]
}

# --- EventBridge Scheduler（→ Lambda A） ---
module "scheduler" {
  source = "../../modules/scheduler"

  name                         = "${local.name}-producer"
  target_function_arn          = module.lambda_producer.function_arn
  schedule_expression          = var.schedule_expression
  schedule_expression_timezone = var.schedule_timezone
  state                        = var.schedule_state

  # コンテキスト属性はScheduler側で置換される。jsonencodeは使わず、文字列で書く
  input_json = trimspace(<<-EOT
    {"action":"${var.schedule_action}","scheduled_time":"<aws.scheduler.scheduled-time>"}
  EOT
  )
}