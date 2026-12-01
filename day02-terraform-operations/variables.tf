variable "aws_region" {
  type    = string
  default = "ap-northeast-1"
}

variable "aws_profile" {
  type    = string
  default = null
}

variable "environment" {
  type        = string
  description = "環境名。リソース名に含まれるため、変更するとReplaceが発生する"
  default     = "dev"

  validation {
    condition     = contains(["dev", "stg", "prod"], var.environment)
    error_message = "environment must be one of: dev, stg, prod."
  }
}

variable "name_prefix" {
  type    = string
  default = "rehab-day02"
}

variable "bucket_purposes" {
  type        = set(string)
  description = "作成するバケットの用途。for_eachのキーになる"
  default     = ["logs", "data"]
}

variable "extra_tags" {
  type        = map(string)
  description = "共通タグへの追加分（In-place Update検証用）"
  default     = {}
}

variable "role_max_session_duration" {
  type        = number
  description = "Roleの最大セッション時間（秒）。In-place Update検証用"
  default     = 3600

  validation {
    condition     = var.role_max_session_duration >= 3600 && var.role_max_session_duration <= 43200
    error_message = "role_max_session_duration must be between 3600 and 43200."
  }
}