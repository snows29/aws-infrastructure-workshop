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
  default = "rehab-day05"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

# --- Endpoint（検証用の切り替え） ---
variable "enable_s3_gateway" {
  type    = bool
  default = true
}

variable "interface_services" {
  type    = set(string)
  default = ["ssm", "ssmmessages", "ec2messages"]
}

variable "endpoint_private_dns_enabled" {
  type    = bool
  default = true
}

variable "s3_endpoint_policy_mode" {
  type        = string
  description = "S3 Gateway EndpointのPolicy。full / al2023_repo_only / deny_all"
  default     = "full"

  validation {
    condition     = contains(["full", "al2023_repo_only", "deny_all"], var.s3_endpoint_policy_mode)
    error_message = "s3_endpoint_policy_mode must be one of: full, al2023_repo_only, deny_all."
  }
}