variable "name" {
  type        = string
  description = "S3バケット名（グローバルで一意）"
}

variable "force_destroy" {
  type        = bool
  description = "trueなら、バケット内の全バージョン・削除マーカーごとDestroyで削除する"
  default     = false
}

variable "versioning_status" {
  type        = string
  description = "Versioningの状態（Enabled / Suspended）。一度有効化すると、未設定の状態には戻せない"
  default     = "Enabled"

  validation {
    condition     = contains(["Enabled", "Suspended"], var.versioning_status)
    error_message = "versioning_status は Enabled または Suspended を指定すること。"
  }
}

variable "public_access_block" {
  type = object({
    block_public_acls       = bool
    block_public_policy     = bool
    ignore_public_acls      = bool
    restrict_public_buckets = bool
  })
  description = "Public Access Blockの4項目。既定はすべてtrue"
  default = {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }
}

# --- Lifecycle ---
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
  description = "STANDARD_IAへ遷移するまでの日数（30日以上）"
  default     = 30

  validation {
    condition     = var.transition_days >= 30
    error_message = "transition_days は30以上を指定すること。"
  }
}

variable "expiration_days" {
  type        = number
  description = "現行バージョンを失効させるまでの日数（transition_daysより大きくすること）"
  default     = 90

  validation {
    condition     = var.expiration_days >= 1
    error_message = "expiration_days は1以上を指定すること。"
  }
}

variable "noncurrent_expiration_days" {
  type        = number
  description = "非現行バージョンを完全削除するまでの日数（非現行になってからの日数）"
  default     = 30

  validation {
    condition     = var.noncurrent_expiration_days >= 1
    error_message = "noncurrent_expiration_days は1以上を指定すること。"
  }
}

variable "abort_incomplete_multipart_days" {
  type        = number
  description = "未完了のマルチパートアップロードを中止するまでの日数"
  default     = 7

  validation {
    condition     = var.abort_incomplete_multipart_days >= 1
    error_message = "abort_incomplete_multipart_days は1以上を指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "バケットに付与する追加タグ"
  default     = {}
}

# --- day07追加分 ---

variable "sse_algorithm" {
  type        = string
  description = "デフォルト暗号化のアルゴリズム（AES256 = SSE-S3 / aws:kms = SSE-KMS）"
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "aws:kms"], var.sse_algorithm)
    error_message = "sse_algorithm は AES256 または aws:kms を指定すること。"
  }
}

variable "kms_key_arn" {
  type        = string
  description = "SSE-KMSに使うKMSキーのARN（sse_algorithm が aws:kms のとき必須）"
  default     = null
}

variable "bucket_key_enabled" {
  type        = bool
  description = "S3 Bucket Keyを有効にするか（SSE-KMSのときのみ有効）"
  default     = true
}

variable "enforce_tls" {
  type        = bool
  description = "TLS以外の通信（aws:SecureTransport = false）を全員に対してDenyするか"
  default     = true
}

variable "deny_principal_arns" {
  type        = list(string)
  description = "s3:GetObject / s3:PutObject を明示的にDenyするIAMロール等のARN"
  default     = []
}