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
  default     = "rehab-day10"
}

variable "force_destroy" {
  type        = bool
  description = "学習環境用。trueなら全バージョン・削除マーカーごとDestroyで削除する"
  default     = true
}

variable "config_resource_types" {
  type        = list(string)
  description = "AWS Configで記録するリソースタイプ"
  default     = ["AWS::S3::Bucket"]
}