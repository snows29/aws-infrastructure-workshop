data "aws_caller_identity" "current" {}

# --- 実行ロール（Step Functionsが引き受けてLambdaを呼び出す） ---
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-sfn"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

locals {
  # 関数ARNと、バージョン・エイリアス用の「<ARN>:*」
  invoke_resources = flatten([for arn in var.lambda_function_arns : [arn, "${arn}:*"]])
}

data "aws_iam_policy_document" "invoke" {
  statement {
    sid       = "InvokeLambda"
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = local.invoke_resources
  }
}

resource "aws_iam_role_policy" "invoke" {
  name   = "invoke-lambda"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.invoke.json
}

# --- ステートマシン（Standard。ログ出力は有効にしない） ---
resource "aws_sfn_state_machine" "this" {
  name       = var.name
  role_arn   = aws_iam_role.this.arn
  type       = "STANDARD"
  definition = var.definition

  tags = merge(var.tags, { Name = var.name })

  # 実行ロールの権限付与後に作成する
  depends_on = [aws_iam_role_policy.invoke]
}