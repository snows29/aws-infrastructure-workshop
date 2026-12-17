# デプロイパッケージ（zipはenvironments/dev/.terraform/配下に出力し、Git管理対象外にする）
data "archive_file" "this" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.root}/.terraform/${var.name}.zip"
}

# --- CloudWatch Logs ---
# Lambdaの自動作成に任せず、Terraformで作成して保持期間を制御する
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_in_days

  tags = merge(var.tags, { Name = "${var.name}-logs" })
}

# --- 実行ロール ---
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-exec"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

# Log Groupは作成済みのため、CreateLogGroupは付与しない
data "aws_iam_policy_document" "logs" {
  statement {
    sid     = "WriteOwnLogs"
    effect  = "Allow"
    actions = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = [
      "${aws_cloudwatch_log_group.this.arn}:*",
    ]
  }
}

resource "aws_iam_role_policy" "logs" {
  name   = "logs"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.logs.json
}

# 実行権限の追加（任意）
resource "aws_iam_role_policy" "extra" {
  count = var.enable_extra_policy ? 1 : 0

  name   = "extra"
  role   = aws_iam_role.this.id
  policy = var.extra_policy_json

  lifecycle {
    precondition {
      condition     = var.extra_policy_json != null
      error_message = "enable_extra_policy が true の場合は extra_policy_json を指定すること。"
    }
  }
}

# --- Lambda関数 ---
resource "aws_lambda_function" "this" {
  function_name = var.name
  role          = aws_iam_role.this.arn
  runtime       = var.runtime
  handler       = var.handler
  architectures = [var.architecture]
  timeout       = var.timeout
  memory_size   = var.memory_size

  filename         = data.archive_file.this.output_path
  source_code_hash = data.archive_file.this.output_base64sha256

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.this.name
  }

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [1] : []

    content {
      variables = var.environment_variables
    }
  }

  tags = merge(var.tags, { Name = var.name })

  # ログ出力権限の付与後に関数を作成する
  depends_on = [aws_iam_role_policy.logs]
}