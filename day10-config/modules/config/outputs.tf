output "recorder_name" {
  value = aws_config_configuration_recorder.this.name
}

output "delivery_channel_name" {
  value = aws_config_delivery_channel.this.name
}

output "role_arn" {
  value = aws_iam_role.this.arn
}

output "rule_names" {
  value = { for k, r in aws_config_config_rule.this : k => r.name }
}