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
  default     = "rehab-day16"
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

variable "instance_type" {
  type        = string
  description = "EC2 のインスタンスタイプ"
  default     = "t3.micro"
}

variable "allowed_ingress_cidrs" {
  type        = list(string)
  description = "ALB への接続を許可する送信元 IPv4 CIDR（自分のグローバル IP の /32 など。必須）"
}

variable "health_check_path" {
  type        = string
  description = "ヘルスチェックのパス"
  default     = "/health"
}

variable "health_check_interval_seconds" {
  type        = number
  description = "ヘルスチェックの間隔（秒）"
  default     = 15
}

variable "health_check_timeout_seconds" {
  type        = number
  description = "ヘルスチェックのタイムアウト（秒）"
  default     = 5
}

variable "health_check_healthy_threshold" {
  type        = number
  description = "正常と判定するまでの連続成功回数"
  default     = 2
}

variable "health_check_unhealthy_threshold" {
  type        = number
  description = "異常と判定するまでの連続失敗回数"
  default     = 2
}

variable "deregistration_delay_seconds" {
  type        = number
  description = "登録解除時の待ち時間（秒。学習用に短縮）"
  default     = 30
}

variable "deletion_protection" {
  type        = bool
  description = "ALB の削除保護（学習用に無効）"
  default     = false
}

variable "fixed_response_rules" {
  type = map(object({
    priority      = number
    path_patterns = list(string)
    status_code   = string
    content_type  = optional(string, "text/plain")
    message_body  = optional(string, "")
  }))
  description = "固定レスポンスを返す Listener Rule（検証用）"
  default = {
    blocked = {
      priority      = 10
      path_patterns = ["/blocked*"]
      status_code   = "403"
      message_body  = "blocked by alb rule"
    }
  }
}