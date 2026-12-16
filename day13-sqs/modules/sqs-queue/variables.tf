variable "name" {
  type        = string
  description = "キュー名（DLQ名は「<name>-dlq」になる）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,75}$", var.name))
    error_message = "name は英数字・ハイフン・アンダースコアで1〜75文字にすること。"
  }
}

variable "visibility_timeout_seconds" {
  type        = number
  description = "Visibility Timeout（秒、0〜43200）。Lambda連携では関数Timeoutの6倍以上を推奨"
  default     = 60

  validation {
    condition     = var.visibility_timeout_seconds >= 0 && var.visibility_timeout_seconds <= 43200
    error_message = "visibility_timeout_seconds は0以上43200以下を指定すること。"
  }
}

variable "message_retention_seconds" {
  type        = number
  description = "メッセージの保持期間（秒、60〜1209600）"
  default     = 345600

  validation {
    condition     = var.message_retention_seconds >= 60 && var.message_retention_seconds <= 1209600
    error_message = "message_retention_seconds は60以上1209600以下を指定すること。"
  }
}

variable "dlq_message_retention_seconds" {
  type        = number
  description = "DLQのメッセージ保持期間（秒、60〜1209600）。元のキュー以上にする"
  default     = 1209600

  validation {
    condition     = var.dlq_message_retention_seconds >= 60 && var.dlq_message_retention_seconds <= 1209600
    error_message = "dlq_message_retention_seconds は60以上1209600以下を指定すること。"
  }
}

variable "max_receive_count" {
  type        = number
  description = "DLQへ移動するまでの最大受信回数。Lambda連携では5以上を推奨"
  default     = 5

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000
    error_message = "max_receive_count は1以上1000以下を指定すること。"
  }
}

variable "receive_wait_time_seconds" {
  type        = number
  description = "ロングポーリングの既定の待機秒数（0〜20。0はショートポーリング）"
  default     = 0

  validation {
    condition     = var.receive_wait_time_seconds >= 0 && var.receive_wait_time_seconds <= 20
    error_message = "receive_wait_time_seconds は0以上20以下を指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "リソースに付与する追加タグ"
  default     = {}
}