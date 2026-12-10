variable "name" {
  type        = string
  description = "Log Group名（例: /rehab-day09/dev/app）"
}

variable "retention_in_days" {
  type        = number
  description = "ログの保持日数。無期限（0）は指定できない"
  default     = 30

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.retention_in_days
    )
    error_message = "retention_in_days は、CloudWatch Logsが受け付ける保持日数（1, 3, 5, 7, 14, 30, ...）のいずれかを指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "Log Groupに付与する追加タグ"
  default     = {}
}