variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

# --- Gateway Endpoint (S3) ---
variable "enable_s3_gateway" {
  type    = bool
  default = true
}

variable "route_table_ids" {
  type        = list(string)
  description = "Gateway Endpointのルートを追加するRoute Table"
  default     = []
}

variable "s3_endpoint_policy" {
  type        = string
  description = "S3 Gateway EndpointのEndpoint Policy（JSON）。nullなら全アクセス許可"
  default     = null
}

# --- Interface Endpoint ---
variable "interface_services" {
  type        = set(string)
  description = "Interface Endpointを作るサービス名（ssm, ssmmessages, ec2messages など）"
  default     = ["ssm", "ssmmessages", "ec2messages"]
}

variable "subnet_ids" {
  type        = list(string)
  description = "Interface EndpointのENIを置くSubnet"
  default     = []
}

variable "allowed_cidr_blocks" {
  type        = set(string)
  description = "Interface Endpointに443で接続を許可するCIDR"
  default     = []
}

variable "private_dns_enabled" {
  type    = bool
  default = true
}

variable "tags" {
  type    = map(string)
  default = {}
}