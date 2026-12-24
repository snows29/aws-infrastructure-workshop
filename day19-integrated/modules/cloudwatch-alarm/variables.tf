variable "alarm_name" {
  type        = string
  description = "アラーム名"
}

variable "alarm_description" {
  type        = string
  description = "アラームの説明"
  default     = ""
}

variable "namespace" {
  type        = string
  description = "監視対象メトリクスの名前空間（例: AWS/Logs）"
}

variable "metric_name" {
  type        = string
  description = "監視対象のメトリクス名（例: IncomingLogEvents）"
}

variable "dimensions" {
  type        = map(string)
  description = "メトリクスのディメンション（例: { LogGroupName = \"...\" }）"
  default     = {}
}

variable "statistic" {
  type        = string
  description = "評価に使う統計（Sum / Average / Minimum / Maximum / SampleCount）"
  default     = "Sum"

  validation {
    condition     = contains(["Sum", "Average", "Minimum", "Maximum", "SampleCount"], var.statistic)
    error_message = "statistic は Sum / Average / Minimum / Maximum / SampleCount のいずれかを指定すること。"
  }
}

variable "period" {
  type        = number
  description = "評価の1期間の長さ（秒）。10 / 20 / 30、または60の倍数"
  default     = 60

  validation {
    condition     = contains([10, 20, 30], var.period) || (var.period >= 60 && var.period % 60 == 0)
    error_message = "period は10 / 20 / 30、または60の倍数を指定すること。"
  }
}

variable "evaluation_periods" {
  type        = number
  description = "評価に使う直近の期間の数（N）"
  default     = 1

  validation {
    condition     = var.evaluation_periods >= 1
    error_message = "evaluation_periods は1以上を指定すること。"
  }
}

variable "datapoints_to_alarm" {
  type        = number
  description = "ALARMにするために、閾値を超える必要がある期間の数（M of N の M）。nullなら evaluation_periods と同じ"
  default     = null
}

variable "threshold" {
  type        = number
  description = "閾値"
}

variable "comparison_operator" {
  type        = string
  description = "閾値との比較方法"
  default     = "GreaterThanOrEqualToThreshold"

  validation {
    condition = contains(
      ["GreaterThanOrEqualToThreshold", "GreaterThanThreshold", "LessThanThreshold", "LessThanOrEqualToThreshold"],
      var.comparison_operator
    )
    error_message = "comparison_operator は、GreaterThanOrEqualToThreshold / GreaterThanThreshold / LessThanThreshold / LessThanOrEqualToThreshold のいずれかを指定すること。"
  }
}

variable "treat_missing_data" {
  type        = string
  description = "データがない期間の扱い（missing / ignore / breaching / notBreaching）"
  default     = "missing"

  validation {
    condition     = contains(["missing", "ignore", "breaching", "notBreaching"], var.treat_missing_data)
    error_message = "treat_missing_data は missing / ignore / breaching / notBreaching のいずれかを指定すること。"
  }
}

variable "actions_enabled" {
  type        = bool
  description = "falseなら、状態が遷移しても、アクション（通知）を実行しない"
  default     = true
}

variable "alarm_actions" {
  type        = list(string)
  description = "ALARMに遷移したときに実行するアクション（SNSトピックのARNなど）"
  default     = []
}

variable "ok_actions" {
  type        = list(string)
  description = "OKに遷移したときに実行するアクション（SNSトピックのARNなど）"
  default     = []
}

variable "tags" {
  type        = map(string)
  description = "アラームに付与する追加タグ"
  default     = {}
}