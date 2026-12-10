resource "aws_sns_topic" "this" {
  name = var.name

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_sns_topic_subscription" "email" {
  for_each = var.email_subscriptions

  topic_arn = aws_sns_topic.this.arn
  protocol  = "email"
  endpoint  = each.value
}