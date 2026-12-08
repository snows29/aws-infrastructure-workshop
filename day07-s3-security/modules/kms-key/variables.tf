variable "name" {
  type        = string
  description = "キーのエイリアス名（alias/ の後ろ）と、Nameタグに使う名前"
}

variable "deletion_window_in_days" {
  type        = number
  description = "Destroy後、キーが削除待ちになる日数（7〜30）"
  default     = 7

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days は7〜30を指定すること。"
  }
}

variable "enable_key_rotation" {
  type        = bool
  description = "キーの自動ローテーションを有効にするか"
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "キーに付与する追加タグ"
  default     = {}
}