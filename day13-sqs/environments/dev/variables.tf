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
  default     = "rehab-day13"
}

variable "log_retention_in_days" {
  type        = number
  description = "Log Groupの保持日数"
  default     = 7
}

variable "visibility_timeout_seconds" {
  type        = number
  description = "キューのVisibility Timeout（秒）"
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

variable "lambda_timeout" {
  type        = number
  description = "Lambdaのタイムアウト秒数"
  default     = 10
}

variable "batch_size" {
  type        = number
  description = "ESMのバッチサイズ"
  default     = 1
}

variable "trigger_enabled" {
  type        = bool
  description = "ESM（SQSトリガー）を有効にするか"
  default     = true
}

variable "fail_enabled" {
  type        = bool
  description = "action が fail のメッセージで、Lambdaを意図的に失敗させるか"
  default     = true
}

variable "grant_sqs_permission" {
  type        = bool
  description = "Lambda実行ロールにSQSの受信権限を付与するか（権限検証用）"
  default     = true
}