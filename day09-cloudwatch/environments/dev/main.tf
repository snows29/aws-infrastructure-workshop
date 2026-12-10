locals {
  environment = "dev"
  name        = "${var.name_prefix}-${local.environment}"
}

module "cloudwatch_log_group" {
  source = "../../modules/cloudwatch-log-group"

  name              = "/${var.name_prefix}/${local.environment}/app"
  retention_in_days = var.log_retention_in_days
}

module "sns" {
  source = "../../modules/sns"

  name                = "${local.name}-alarm"
  email_subscriptions = var.notification_emails
}

# 監視対象（Log Group）と通知先（SNS）は別モジュール。アラームはSNSのARNを参照するだけ
module "cloudwatch_alarm" {
  source = "../../modules/cloudwatch-alarm"

  alarm_name        = "${local.name}-log-events"
  alarm_description = "Log Groupのログイベント数が閾値を超えたら通知する"

  namespace   = "AWS/Logs"
  metric_name = "IncomingLogEvents"
  dimensions  = { LogGroupName = module.cloudwatch_log_group.name }
  statistic   = "Sum"

  period              = var.alarm_period
  evaluation_periods  = var.alarm_evaluation_periods
  datapoints_to_alarm = var.alarm_datapoints_to_alarm
  threshold           = var.alarm_threshold
  treat_missing_data  = var.alarm_treat_missing_data

  actions_enabled = var.alarm_actions_enabled
  alarm_actions   = [module.sns.topic_arn]
  ok_actions      = var.notify_on_ok ? [module.sns.topic_arn] : []
}