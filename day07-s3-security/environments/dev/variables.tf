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
  default     = "rehab-day07"
}

variable "force_destroy" {
  type        = bool
  description = "学習環境用。trueなら全バージョン・削除マーカーごとDestroyで削除する"
  default     = true
}

variable "sse_algorithm" {
  type        = string
  description = "デフォルト暗号化のアルゴリズム（aws:kms / AES256）"
  default     = "aws:kms"

  validation {
    condition     = contains(["AES256", "aws:kms"], var.sse_algorithm)
    error_message = "sse_algorithm は AES256 または aws:kms を指定すること。"
  }
}

variable "grant_kms_access" {
  type        = bool
  description = "検証用ロールのIAMポリシーに、KMSキーの利用許可を含めるか"
  default     = true
}

variable "enforce_tls" {
  type        = bool
  description = "TLS以外の通信をバケットポリシーでDenyするか"
  default     = true
}

variable "deny_test_role" {
  type        = bool
  description = "検証用ロールのGetObject / PutObjectをバケットポリシーで明示的にDenyするか"
  default     = false
}