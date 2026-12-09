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
  default     = "rehab-day08"
}

variable "vpc_cidr" {
  type        = string
  description = "VPCのCIDR"
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "Public SubnetのCIDR（AZごとに1つ）"
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "Private SubnetのCIDR（AZごとに1つ）"
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "instance_type" {
  type        = string
  description = "EC2のインスタンスタイプ"
  default     = "t3.micro"
}

variable "db_engine_version" {
  type        = string
  description = "PostgreSQLのバージョン"
  default     = "17"
}

variable "db_instance_class" {
  type        = string
  description = "DBインスタンスクラス"
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  type        = number
  description = "ストレージ容量（GiB）"
  default     = 20
}

variable "db_backup_retention_period" {
  type        = number
  description = "自動バックアップの保持日数（学習用に0で無効）"
  default     = 0
}

variable "db_apply_immediately" {
  type        = bool
  description = "DBの変更を即時に適用するか（検証のため既定でtrue）"
  default     = true
}

variable "db_deletion_protection" {
  type        = bool
  description = "学習環境用。Destroyできるよう既定でfalse"
  default     = false
}

variable "db_skip_final_snapshot" {
  type        = bool
  description = "学習環境用。削除時に最終スナップショットを作成しない"
  default     = true
}

variable "db_parameters" {
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string, "immediate")
  }))
  description = "DBパラメータグループのパラメータ（リスト全体を指定する）"
  default = [
    { name = "log_min_duration_statement", value = "1000", apply_method = "immediate" },
  ]
}

variable "enable_rds_ingress" {
  type        = bool
  description = "RDS側のSecurity Groupで、EC2からの5432を許可するか（切り分け検証用）"
  default     = true
}

variable "enable_ec2_egress" {
  type        = bool
  description = "EC2側のSecurity Groupで、RDSへの5432を許可するか（切り分け検証用）"
  default     = true
}