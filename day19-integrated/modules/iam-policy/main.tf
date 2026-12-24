resource "aws_iam_policy" "this" {
  name   = var.name
  policy = var.policy_json

  tags = var.tags
}