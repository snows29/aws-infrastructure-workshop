variable "name" {
  type        = string
  description = "Security Group 名（英数字・ハイフン・アンダースコア、200文字以内）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,200}$", var.name))
    error_message = "name は、英数字・ハイフン・アンダースコアのみ、200文字以内で指定すること。"
  }
}

variable "vpc_id" {
  type        = string
  description = "Security Group を作成する VPC の ID"
}

variable "ingress_rules" {
  type = map(object({
    description = string
    ip_protocol = string
    from_port   = number
    to_port     = number
    cidr_ipv4   = string
  }))
  description = "インバウンドルール（キー：識別名）。ルールごとに独立したリソースとして管理する"
  default     = {}

  validation {
    condition     = alltrue([for r in values(var.ingress_rules) : can(cidrnetmask(r.cidr_ipv4))])
    error_message = "cidr_ipv4 には、IPv4 の CIDR を指定すること。"
  }

  validation {
    condition     = alltrue([for r in values(var.ingress_rules) : contains(["tcp", "udp"], r.ip_protocol)])
    error_message = "ip_protocol は、tcp / udp のいずれかを指定すること。"
  }

  validation {
    condition     = alltrue([for r in values(var.ingress_rules) : r.from_port >= 0 && r.to_port <= 65535 && r.from_port <= r.to_port])
    error_message = "from_port と to_port は、0〜65535 の範囲で、from_port が to_port 以下になるように指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "各リソースに付与する追加タグ"
  default     = {}
}