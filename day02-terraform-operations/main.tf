# --- Data Source ---
data "aws_caller_identity" "current" {}

# 既存リソース参照：AWS管理ポリシー
data "aws_iam_policy" "s3_read_only" {
  arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

# --- Locals ---
locals {
  account_id = data.aws_caller_identity.current.account_id
  name_base  = "${var.name_prefix}-${var.environment}"

  common_tags = merge(
    { Environment = var.environment },
    var.extra_tags,
  )
}

# --- S3: for_each（追加・削除の差分確認用） ---
resource "aws_s3_bucket" "this" {
  for_each = var.bucket_purposes

  bucket        = "${local.name_base}-${each.key}-${local.account_id}"
  force_destroy = true

  tags = merge(local.common_tags, { Purpose = each.key })
}

# --- S3: prevent_destroy の検証用（空のまま使う） ---
resource "aws_s3_bucket" "protected" {
  bucket = "${local.name_base}-protected-${local.account_id}"

  tags = merge(local.common_tags, { Purpose = "protected" })

  lifecycle {
    prevent_destroy = true # 検証完了後のDestroy前に false へ変更すること
  }
}

# --- IAM ---
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }
  }
}

resource "aws_iam_role" "reader" {
  name                 = "${local.name_base}-reader"
  description          = "Day2 reader role"
  max_session_duration = var.role_max_session_duration
  assume_role_policy   = data.aws_iam_policy_document.assume_role.json

  tags = local.common_tags

  lifecycle {
    ignore_changes = [description] # 手動変更を無視する挙動の検証用
  }
}

resource "aws_iam_role_policy_attachment" "reader_s3_read_only" {
  role       = aws_iam_role.reader.name
  policy_arn = data.aws_iam_policy.s3_read_only.arn
}