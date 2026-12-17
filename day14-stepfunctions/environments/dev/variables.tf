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
  default     = "rehab-day14"
}

variable "log_retention_in_days" {
  type        = number
  description = "Lambda用Log Groupの保持日数"
  default     = 7
}

variable "task_timeout_seconds" {
  type        = number
  description = "Lambda呼び出しタスクのタイムアウト秒数（TimeoutSeconds）"
  default     = 5
}

variable "retry_interval_seconds" {
  type        = number
  description = "Retryの最初の再試行までの待機秒数（IntervalSeconds）"
  default     = 2
}

variable "retry_max_attempts" {
  type        = number
  description = "Retryの最大再試行回数（MaxAttempts。0なら再試行しない）"
  default     = 2
}

variable "retry_backoff_rate" {
  type        = number
  description = "Retryの待機時間の倍率（BackoffRate。1以上）"
  default     = 2
}