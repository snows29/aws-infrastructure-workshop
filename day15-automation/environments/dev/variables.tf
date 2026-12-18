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
  default     = "rehab-day15"
}

variable "log_retention_in_days" {
  type        = number
  description = "Lambda用Log Groupの保持日数"
  default     = 7
}

# --- Scheduler ---
variable "schedule_expression" {
  type        = string
  description = "Schedulerのスケジュール式"
  default     = "rate(2 minutes)"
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
  description = "Schedulerが Lambda A へ渡す action の値"
  default     = "ok"
}

# --- SQS ---
variable "visibility_timeout_seconds" {
  type        = number
  description = "キューのVisibility Timeout（秒）。Lambda Bの関数Timeoutの6倍以上を推奨"
  default     = 60
}

variable "message_retention_seconds" {
  type        = number
  description = "キューのメッセージ保持期間（秒）"
  default     = 345600
}

variable "dlq_message_retention_seconds" {
  type        = number
  description = "DLQのメッセージ保持期間（秒）"
  default     = 1209600
}

variable "max_receive_count" {
  type        = number
  description = "DLQへ移動するまでの最大受信回数（検証時間の短縮のため3。公式の推奨は5以上）"
  default     = 3
}

# --- Lambda B ---
variable "duplicate_as_success" {
  type        = bool
  description = "実行名の重複（ExecutionAlreadyExists）を、重複メッセージとして成功扱いにするか"
  default     = true
}

# --- Step Functions ---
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