output "log_group_name" {
  value = module.cloudwatch_log_group.name
}

output "sns_topic_arn" {
  value = module.sns.topic_arn
}

output "alarm_name" {
  value = module.cloudwatch_alarm.alarm_name
}