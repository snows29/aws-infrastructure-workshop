data "aws_caller_identity" "current" {}

# スケジュール自体にはタグを付けられないため、Schedule Groupを作成してタグ・残存確認の単位にする
resource "aws_scheduler_schedule_group" "this" {
  name = var.name

  tags = merge(var.tags, { Name = "${var.name}-group" })
}

# --- 実行ロール（Schedulerが引き受けてLambdaを呼び出す） ---
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

data "aws_iam_policy_document" "invoke" {
  statement {
    sid       = "InvokeTargetFunction"
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = [var.target_function_arn]
  }
}

resource "aws_iam_role_policy" "invoke" {
  count = var.grant_invoke_permission ? 1 : 0

  name   = "invoke"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.invoke.json
}

# --- スケジュール ---
resource "aws_scheduler_schedule" "this" {
  name       = var.name
  group_name = aws_scheduler_schedule_group.this.name
  state      = var.state

  schedule_expression          = var.schedule_expression
  schedule_expression_timezone = var.schedule_expression_timezone

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = var.target_function_arn
    role_arn = aws_iam_role.this.arn
    input    = var.input_json

    retry_policy {
      maximum_retry_attempts       = var.maximum_retry_attempts
      maximum_event_age_in_seconds = var.maximum_event_age_in_seconds
    }
  }

  # 最初の発火までに実行ロールの権限を付与しておく
  depends_on = [aws_iam_role_policy.invoke]
}