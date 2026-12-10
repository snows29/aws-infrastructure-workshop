variable "name" {
  type        = string
  description = "SNSトピック名"
}

variable "email_subscriptions" {
  type        = map(string)
  description = "Eメールの購読先（キー: 識別名、値: メールアドレス）。購読には、受信したメールでの確認が必要"
  default     = {}
}

variable "tags" {
  type        = map(string)
  description = "トピックに付与する追加タグ"
  default     = {}
}