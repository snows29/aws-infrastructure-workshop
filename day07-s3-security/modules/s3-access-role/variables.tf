variable "name" {
  type        = string
  description = "ロール名のプレフィックス（ロール名は <name>-s3-access になる）"
}

variable "trusted_principal_arns" {
  type        = list(string)
  description = "このロールを引き受けられるプリンシパルのARN"
}

variable "bucket_arn" {
  type        = string
  description = "アクセス対象のS3バケットのARN"
}

variable "kms_key_arn" {
  type        = string
  description = "バケットの暗号化に使うKMSキーのARN"
}

variable "grant_kms_access" {
  type        = bool
  description = "trueなら、IAMポリシーにKMSキーの利用許可を含める"
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "ロールに付与する追加タグ"
  default     = {}
}