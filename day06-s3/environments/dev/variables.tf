variable "aws_region" {
  type        = string
  description = "AWSリージョン"
  default     = "ap-northeast-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS Profile名（nullなら既定の認証情報）"
  default     = null
}

variable "name_prefix" {
  type        = string
  description = "リソース名のプレフィックス"
  default     = "rehab-day06"
}

variable "force_destroy" {
  type        = bool
  description = "学習環境用。trueなら全バージョン・削除マーカーごとDestroyで削除する"
  default     = true
}

variable "versioning_status" {
  type        = string
  description = "Versioningの状態（Enabled / Suspended）"
  default     = "Enabled"
}

variable "public_access_block" {
  type = object({
    block_public_acls       = bool
    block_public_policy     = bool
    ignore_public_acls      = bool
    restrict_public_buckets = bool
  })
  description = "Public Access Blockの4項目"
  default = {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }
}

variable "enable_lifecycle" {
  type        = bool
  description = "Lifecycle設定を作成するか"
  default     = true
}

variable "lifecycle_prefix" {
  type        = string
  description = "遷移・失効ルールの対象プレフィックス"
  default     = "logs/"
}

variable "transition_days" {
  type        = number
  description = "STANDARD_IAへ遷移するまでの日数"
  default     = 30
}

variable "expiration_days" {
  type        = number
  description = "現行バージョンを失効させるまでの日数"
  default     = 90
}

variable "noncurrent_expiration_days" {
  type        = number
  description = "非現行バージョンを完全削除するまでの日数"
  default     = 30
}