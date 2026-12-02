variable "name" {
  type        = string
  description = "リソース名のプレフィックス"
}

variable "vpc_cidr" {
  type        = string
  description = "VPCのCIDR"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR block."
  }
}

variable "public_subnets" {
  type        = map(string)
  description = "Public Subnet。キー=AZ名、値=CIDR"

  validation {
    condition     = alltrue([for c in values(var.public_subnets) : can(cidrhost(c, 0))])
    error_message = "All public_subnets values must be valid CIDR blocks."
  }
}

variable "private_subnets" {
  type        = map(string)
  description = "Private Subnet。キー=AZ名、値=CIDR"

  validation {
    condition     = alltrue([for c in values(var.private_subnets) : can(cidrhost(c, 0))])
    error_message = "All private_subnets values must be valid CIDR blocks."
  }
}

variable "tags" {
  type        = map(string)
  description = "全リソースに付与する追加タグ"
  default     = {}
}