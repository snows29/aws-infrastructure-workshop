variable "aws_region" {
  type    = string
  default = "ap-northeast-1"
}

variable "aws_profile" {
  type    = string
  default = null
}

variable "name_prefix" {
  type    = string
  default = "rehab-day03"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "AZの順に割り当てるPublic SubnetのCIDR。要素数がAZ数になる"
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "AZの順に割り当てるPrivate SubnetのCIDR。public_subnet_cidrsと同じ要素数にする"
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}