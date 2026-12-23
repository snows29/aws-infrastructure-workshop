variable "aws_region" {
  type        = string
  description = "AWS リージョン"
  default     = "ap-northeast-1"
}

variable "aws_profile" {
  type        = string
  description = "使用する AWS Profile 名（null なら既定の認証情報）"
  default     = null
}

variable "name_prefix" {
  type        = string
  description = "リソース名のプレフィックス"
  default     = "rehab-day18"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC の CIDR"
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "Public Subnet の CIDR（要素数が使用する AZ 数）"
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "Private Subnet の CIDR（Public Subnet と同じ要素数）"
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "iam_policy_actions" {
  type        = list(string)
  description = "IAM Policy で許可する S3 のアクション（検証用に tfvars で変更できる）"
  default     = ["s3:GetObject", "s3:ListBucket"]

  validation {
    condition     = length(var.iam_policy_actions) > 0
    error_message = "iam_policy_actions は、1つ以上指定すること。"
  }
}