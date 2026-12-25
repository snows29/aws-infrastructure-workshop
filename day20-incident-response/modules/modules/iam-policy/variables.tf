variable "name" {
  type        = string
  description = "IAM Policy 名（英数字と +=,.@_- のみ、128文字以内）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,128}$", var.name))
    error_message = "name は、英数字と +=,.@_- のみ、128文字以内で指定すること。"
  }
}

variable "policy_json" {
  type        = string
  description = "ポリシードキュメント（JSON 文字列）"

  validation {
    condition     = can(jsondecode(var.policy_json))
    error_message = "policy_json には、有効な JSON を指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "各リソースに付与する追加タグ"
  default     = {}
}