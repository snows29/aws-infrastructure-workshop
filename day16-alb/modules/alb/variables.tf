variable "name" {
  type        = string
  description = "リソース名のプレフィックス（ALB名に使用。英数字とハイフンのみ、29文字以内）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,27}[a-zA-Z0-9])?$", var.name))
    error_message = "name は、英数字とハイフンのみ、先頭と末尾は英数字、29文字以内で指定すること。"
  }
}

variable "vpc_id" {
  type        = string
  description = "ALB と Target Group を作成する VPC の ID"
}

variable "subnet_ids" {
  type        = list(string)
  description = "ALB を配置する Subnet の ID（異なる AZ の Subnet を2つ以上）"

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids は、2つ以上指定すること。"
  }
}

variable "allowed_ingress_cidrs" {
  type        = list(string)
  description = "ALB への接続を許可する送信元 IPv4 CIDR（1つ以上）"

  validation {
    condition     = length(var.allowed_ingress_cidrs) > 0
    error_message = "allowed_ingress_cidrs は、1つ以上指定すること。"
  }

  validation {
    condition     = alltrue([for c in var.allowed_ingress_cidrs : can(cidrnetmask(c))])
    error_message = "allowed_ingress_cidrs には、IPv4 の CIDR を指定すること。"
  }
}

variable "listener_port" {
  type        = number
  description = "Listener のポート番号"
  default     = 80

  validation {
    condition     = var.listener_port >= 1 && var.listener_port <= 65535
    error_message = "listener_port は、1〜65535 の範囲で指定すること。"
  }
}

variable "target_port" {
  type        = number
  description = "ターゲットが受け付けるポート番号"
  default     = 80

  validation {
    condition     = var.target_port >= 1 && var.target_port <= 65535
    error_message = "target_port は、1〜65535 の範囲で指定すること。"
  }
}

variable "targets" {
  type        = map(string)
  description = "登録するインスタンス（キー：識別名、値：インスタンスID）"

  validation {
    condition     = length(var.targets) > 0
    error_message = "targets は、1つ以上指定すること。"
  }
}

variable "target_security_group_ids" {
  type        = map(string)
  description = "ALB からの送信を許可するターゲットの SG（キー：識別名、値：SG ID）"
  default     = {}
}

variable "health_check_path" {
  type        = string
  description = "ヘルスチェックのパス"
  default     = "/"

  validation {
    condition     = can(regex("^/", var.health_check_path))
    error_message = "health_check_path は、/ で始まるパスを指定すること。"
  }
}

variable "health_check_matcher" {
  type        = string
  description = "正常とみなす HTTP ステータスコード（例: 200、200-299、200,301）"
  default     = "200"

  validation {
    condition     = can(regex("^[0-9]{3}([,-][0-9]{3})*$", var.health_check_matcher))
    error_message = "health_check_matcher は、200、200-299、200,301 のような形式で指定すること。"
  }
}

variable "health_check_interval_seconds" {
  type        = number
  description = "ヘルスチェックの間隔（秒。5〜300）"
  default     = 30

  validation {
    condition     = var.health_check_interval_seconds >= 5 && var.health_check_interval_seconds <= 300
    error_message = "health_check_interval_seconds は、5〜300 の範囲で指定すること。"
  }
}

variable "health_check_timeout_seconds" {
  type        = number
  description = "ヘルスチェックのタイムアウト（秒。2〜120。間隔より小さくする）"
  default     = 5

  validation {
    condition     = var.health_check_timeout_seconds >= 2 && var.health_check_timeout_seconds <= 120
    error_message = "health_check_timeout_seconds は、2〜120 の範囲で指定すること。"
  }
}

variable "health_check_healthy_threshold" {
  type        = number
  description = "正常と判定するまでの連続成功回数（2〜10）"
  default     = 5

  validation {
    condition     = var.health_check_healthy_threshold >= 2 && var.health_check_healthy_threshold <= 10
    error_message = "health_check_healthy_threshold は、2〜10 の範囲で指定すること。"
  }
}

variable "health_check_unhealthy_threshold" {
  type        = number
  description = "異常と判定するまでの連続失敗回数（2〜10）"
  default     = 2

  validation {
    condition     = var.health_check_unhealthy_threshold >= 2 && var.health_check_unhealthy_threshold <= 10
    error_message = "health_check_unhealthy_threshold は、2〜10 の範囲で指定すること。"
  }
}

variable "deregistration_delay_seconds" {
  type        = number
  description = "登録解除時にターゲットの処理完了を待つ時間（秒。0〜3600）"
  default     = 300

  validation {
    condition     = var.deregistration_delay_seconds >= 0 && var.deregistration_delay_seconds <= 3600
    error_message = "deregistration_delay_seconds は、0〜3600 の範囲で指定すること。"
  }
}

variable "deletion_protection" {
  type        = bool
  description = "ALB の削除保護を有効にするか"
  default     = true
}

variable "fixed_response_rules" {
  type = map(object({
    priority      = number
    path_patterns = list(string)
    status_code   = string
    content_type  = optional(string, "text/plain")
    message_body  = optional(string, "")
  }))
  description = "固定レスポンスを返す Listener Rule（キー：識別名）"
  default     = {}

  validation {
    condition     = alltrue([for r in values(var.fixed_response_rules) : r.priority >= 1 && r.priority <= 50000])
    error_message = "priority は、1〜50000 の範囲で指定すること。"
  }

  validation {
    condition     = length(distinct([for r in values(var.fixed_response_rules) : r.priority])) == length(var.fixed_response_rules)
    error_message = "priority は、ルール間で重複しない値を指定すること。"
  }

  validation {
    condition     = alltrue([for r in values(var.fixed_response_rules) : can(regex("^[245][0-9]{2}$", r.status_code))])
    error_message = "status_code は、2xx・4xx・5xx のいずれかを指定すること。"
  }

  validation {
    condition     = alltrue([for r in values(var.fixed_response_rules) : length(r.path_patterns) > 0])
    error_message = "path_patterns は、1つ以上指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "各リソースに付与する追加タグ"
  default     = {}
}