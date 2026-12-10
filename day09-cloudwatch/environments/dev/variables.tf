variable "aws_region" {
  type        = string
  description = "AWSリージョン"
  default     = "ap-northeast-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS Profile名（nullなら既定の認証情報）"
  default     = null
}

variable "name_prefix" {
  type        = string
  description = "リソース名のプレフィックス"
  default     = "rehab-day09"
}

variable "log_retention_in_days" {
  type        = number
  description = "Log Groupの保持日数（学習用に1日）"
  default     = 1
}

variable "notification_emails" {
  type        = map(string)
  description = "通知先のメールアドレス（キー: 識別名、値: アドレス）。tfvarsに書く"
  default     = {}
}

variable "alarm_period" {
  type        = number
  description = "アラームの評価1期間の長さ（秒）"
  default     = 60
}

variable "alarm_evaluation_periods" {
  type        = number
  description = "アラームの評価に使う期間の数（N）"
  default     = 1
}

variable "alarm_datapoints_to_alarm" {
  type        = number
  description = "ALARMにするために、閾値を超える必要がある期間の数（M）。nullならNと同じ"
  default     = null
}

variable "alarm_threshold" {
  type        = number
  description = "アラームの閾値（1期間あたりのログイベント数）"
  default     = 1
}

variable "alarm_treat_missing_data" {
  type        = string
  description = "データがない期間の扱い"
  default     = "notBreaching"
}

variable "alarm_actions_enabled" {
  type        = bool
  description = "アラームのアクション（通知）を実行するか（切り分け検証用）"
  default     = true
}

variable "notify_on_ok" {
  type        = bool
  description = "OKへの遷移でも通知するか"
  default     = true
}