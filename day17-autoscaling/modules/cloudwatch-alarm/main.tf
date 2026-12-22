resource "aws_cloudwatch_metric_alarm" "this" {
  alarm_name        = var.alarm_name
  alarm_description = var.alarm_description

  namespace   = var.namespace
  metric_name = var.metric_name
  dimensions  = var.dimensions
  statistic   = var.statistic

  period              = var.period
  evaluation_periods  = var.evaluation_periods
  datapoints_to_alarm = var.datapoints_to_alarm
  threshold           = var.threshold
  comparison_operator = var.comparison_operator
  treat_missing_data  = var.treat_missing_data

  actions_enabled = var.actions_enabled
  alarm_actions   = var.alarm_actions
  ok_actions      = var.ok_actions

  tags = merge(var.tags, { Name = var.alarm_name })

  lifecycle {
    precondition {
      condition     = var.datapoints_to_alarm == null || var.datapoints_to_alarm <= var.evaluation_periods
      error_message = "datapoints_to_alarm は evaluation_periods 以下を指定すること。"
    }
  }
}