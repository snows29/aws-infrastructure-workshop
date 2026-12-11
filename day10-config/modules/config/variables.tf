variable "name" {
  type        = string
  description = "Configuration Recorder / Delivery Channel / IAMロールの名前のプレフィックス"
}

variable "delivery_bucket_name" {
  type        = string
  description = "設定履歴とスナップショットの配信先S3バケット名"
}

variable "resource_types" {
  type        = list(string)
  description = "記録するリソースタイプ（例: AWS::S3::Bucket）。件数が課金に影響するため、絞ること"
  default     = ["AWS::S3::Bucket"]

  validation {
    condition     = length(var.resource_types) >= 1
    error_message = "resource_types は1つ以上を指定すること。"
  }
}

variable "rules" {
  type = map(object({
    source_identifier        = string
    compliance_resource_type = optional(string)
    compliance_resource_id   = optional(string)
  }))
  description = "AWSマネージドルール（キー: ルール名の接尾辞、source_identifier: マネージドルールの識別子）。compliance_resource_id を指定する場合は、compliance_resource_type も指定すること"
  default     = {}
}

variable "tags" {
  type        = map(string)
  description = "各リソースに付与する追加タグ"
  default     = {}
}