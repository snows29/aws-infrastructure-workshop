variable "aws_region" {
  type        = string
  description = "AWSリージョン"
  default     = "ap-northeast-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS CLIのプロファイル名"
  default     = null
}

variable "name_prefix" {
  type        = string
  description = "リソース名のプレフィックス"
  default     = "rehab-day12"
}

variable "log_retention_in_days" {
  type        = number
  description = "Log Groupの保持日数"
  default     = 7
}

variable "schedule_expression" {
  type        = string
  description = "スケジュール式"
  default     = "rate(1 minute)"
}

variable "schedule_timezone" {
  type        = string
  description = "cron式で使うタイムゾーン"
  default     = "Asia/Tokyo"
}

variable "schedule_state" {
  type        = string
  description = "スケジュールの状態（ENABLED / DISABLED）"
  default     = "ENABLED"
}

variable "schedule_action" {
  type        = string
  description = "Lambdaへ渡す入力の action の値（hello / fail）"
  default     = "hello"
}

variable "maximum_retry_attempts" {
  type        = number
  description = "Schedulerの最大再試行回数"
  default     = 2
}

variable "grant_invoke_permission" {
  type        = bool
  description = "Scheduler実行ロールに lambda:InvokeFunction を付与するか（権限検証用）"
  default     = true
}