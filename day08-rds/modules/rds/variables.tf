variable "name" {
  type        = string
  description = "DBインスタンス識別子と、関連リソース名のプレフィックス"
}

variable "vpc_id" {
  type        = string
  description = "RDSを配置するVPCのID"
}

variable "subnet_ids" {
  type        = list(string)
  description = "DB Subnet Groupに含めるサブネットID（2つ以上のAZにまたがること）"

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids は2つ以上を指定すること。"
  }
}

variable "allowed_security_groups" {
  type        = map(string)
  description = "5432への接続を許可するSecurity Group（キー: 識別名、値: Security Group ID）"
  default     = {}
}

variable "engine_version" {
  type        = string
  description = "PostgreSQLのバージョン（17 のようにメジャーのみの指定も可）"
  default     = "17"
}

variable "instance_class" {
  type        = string
  description = "DBインスタンスクラス"
  default     = "db.t4g.micro"
}

variable "allocated_storage" {
  type        = number
  description = "ストレージ容量（GiB）。gp3のPostgreSQLは20以上"
  default     = 20

  validation {
    condition     = var.allocated_storage >= 20
    error_message = "allocated_storage は20以上を指定すること。"
  }
}

variable "db_name" {
  type        = string
  description = "初期作成するデータベース名"
  default     = "rehab"
}

variable "master_username" {
  type        = string
  description = "マスターユーザー名（パスワードはSecrets Managerで管理される）"
  default     = "rehabadmin"
}

variable "multi_az" {
  type        = bool
  description = "Multi-AZ構成にするか"
  default     = false
}

variable "publicly_accessible" {
  type        = bool
  description = "パブリックIPを割り当てるか"
  default     = false
}

variable "backup_retention_period" {
  type        = number
  description = "自動バックアップの保持日数（0で無効）"
  default     = 7

  validation {
    condition     = var.backup_retention_period >= 0 && var.backup_retention_period <= 35
    error_message = "backup_retention_period は0〜35を指定すること。"
  }
}

variable "apply_immediately" {
  type        = bool
  description = "変更をメンテナンスウィンドウを待たず、即時に適用するか"
  default     = false
}

variable "deletion_protection" {
  type        = bool
  description = "削除保護。trueのままではDestroyできない"
  default     = true
}

variable "skip_final_snapshot" {
  type        = bool
  description = "trueなら、削除時に最終スナップショットを作成しない"
  default     = false
}

variable "parameters" {
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string, "immediate")
  }))
  description = "DBパラメータグループに設定するパラメータ（apply_method は immediate / pending-reboot）"
  default     = []

  validation {
    condition     = alltrue([for p in var.parameters : contains(["immediate", "pending-reboot"], p.apply_method)])
    error_message = "apply_method は immediate または pending-reboot を指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "各リソースに付与する追加タグ"
  default     = {}
}