variable "name" {
  type        = string
  description = "リソース名のプレフィックス（英数字・ハイフン・アンダースコア、55文字以内）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,55}$", var.name))
    error_message = "name は、英数字・ハイフン・アンダースコアのみ、55文字以内で指定すること。"
  }
}

variable "vpc_id" {
  type        = string
  description = "Security Group を作成する VPC の ID"
}

variable "subnet_ids" {
  type        = list(string)
  description = "インスタンスを起動する Subnet の ID（異なる AZ の Subnet を2つ以上）"

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids は、2つ以上指定すること。"
  }
}

variable "instance_type" {
  type        = string
  description = "インスタンスタイプ"
  default     = "t3.micro"
}

variable "ami_ssm_parameter_name" {
  type        = string
  description = "AMI ID を取得する SSM パラメータ名"
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-6.18-x86_64"
}

variable "associate_public_ip_address" {
  type        = bool
  description = "Public IP を付与するか"
  default     = true
}

variable "user_data" {
  type        = string
  description = "起動時に実行するスクリプト（null なら指定なし。base64 化はモジュール内で行う）"
  default     = null
}

variable "enable_detailed_monitoring" {
  type        = bool
  description = "詳細モニタリング（1分間隔のメトリクス）を有効にするか（追加料金あり）"
  default     = false
}

variable "min_size" {
  type        = number
  description = "最小台数"

  validation {
    condition     = var.min_size >= 0
    error_message = "min_size は、0以上を指定すること。"
  }
}

variable "max_size" {
  type        = number
  description = "最大台数"

  validation {
    condition     = var.max_size >= 1
    error_message = "max_size は、1以上を指定すること。"
  }
}

variable "desired_capacity" {
  type        = number
  description = "希望台数の初期値（作成時のみ有効。作成後の変更は無視する）"

  validation {
    condition     = var.desired_capacity >= 0
    error_message = "desired_capacity は、0以上を指定すること。"
  }
}

variable "target_group_arns" {
  type        = list(string)
  description = "インスタンスを自動登録する Target Group の ARN"
  default     = []
}

variable "health_check_type" {
  type        = string
  description = "ASG のヘルスチェックの種別（EC2 / ELB）"
  default     = "EC2"

  validation {
    condition     = contains(["EC2", "ELB"], var.health_check_type)
    error_message = "health_check_type は、EC2 / ELB のいずれかを指定すること。"
  }
}

variable "health_check_grace_period_seconds" {
  type        = number
  description = "起動後、ヘルスチェックの結果で置換しない猶予期間（秒）"
  default     = 300

  validation {
    condition     = var.health_check_grace_period_seconds >= 0
    error_message = "health_check_grace_period_seconds は、0以上を指定すること。"
  }
}

variable "default_instance_warmup_seconds" {
  type        = number
  description = "新しいインスタンスがメトリクスに寄与するまでの既定のウォームアップ時間（秒）"
  default     = 300

  validation {
    condition     = var.default_instance_warmup_seconds >= 0
    error_message = "default_instance_warmup_seconds は、0以上を指定すること。"
  }
}

variable "scale_out_adjustment" {
  type        = number
  description = "スケールアウト時に増やす台数（1以上）"
  default     = 1

  validation {
    condition     = var.scale_out_adjustment >= 1
    error_message = "scale_out_adjustment は、1以上を指定すること。"
  }
}

variable "scale_in_adjustment" {
  type        = number
  description = "スケールイン時に減らす台数（1以上の正の値で指定する）"
  default     = 1

  validation {
    condition     = var.scale_in_adjustment >= 1
    error_message = "scale_in_adjustment は、1以上を指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "各リソースとインスタンス・ボリュームに付与するタグ（ASG 起動分には default_tags が付かないため、呼び出し側から渡す）"
  default     = {}
}