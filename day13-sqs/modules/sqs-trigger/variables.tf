variable "name" {
  type        = string
  description = "トリガー名（Nameタグに使う）"
}

variable "function_name" {
  type        = string
  description = "SQSから呼び出すLambda関数名"
}

variable "queue_arn" {
  type        = string
  description = "イベントソースとなるSQSキューのARN"
}

variable "batch_size" {
  type        = number
  description = "1回の呼び出しで渡す最大メッセージ数（1〜10000。10超はバッチウィンドウが1秒以上必要）"
  default     = 10

  validation {
    condition     = var.batch_size >= 1 && var.batch_size <= 10000
    error_message = "batch_size は1以上10000以下を指定すること。"
  }
}

variable "maximum_batching_window_in_seconds" {
  type        = number
  description = "メッセージを集める最大待機秒数（0〜300）。0より大きい場合はVisibility Timeoutに加算して考える"
  default     = 0

  validation {
    condition     = var.maximum_batching_window_in_seconds >= 0 && var.maximum_batching_window_in_seconds <= 300
    error_message = "maximum_batching_window_in_seconds は0以上300以下を指定すること。"
  }
}

variable "enabled" {
  type        = bool
  description = "トリガーを有効にするか"
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "リソースに付与する追加タグ"
  default     = {}
}