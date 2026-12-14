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
  default     = "rehab-day11"
}

variable "timeout" {
  type        = number
  description = "Lambdaのタイムアウト秒数"
  default     = 10
}

variable "memory_size" {
  type        = number
  description = "Lambdaのメモリサイズ（MB）"
  default     = 128
}

variable "greeting" {
  type        = string
  description = "環境変数 GREETING の値"
  default     = "hello"
}

variable "log_retention_in_days" {
  type        = number
  description = "Log Groupの保持日数"
  default     = 7
}

variable "enable_s3_list_permission" {
  type        = bool
  description = "実行ロールに s3:ListAllMyBuckets を付与するか（権限検証用）"
  default     = false
}