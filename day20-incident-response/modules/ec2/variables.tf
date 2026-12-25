variable "name" {
  type        = string
  description = "リソース名のプレフィックス"
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "ami_ssm_parameter_name" {
  type        = string
  description = "AMI IDを取得するSSMパラメータ名"
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-6.18-x86_64"
}

variable "associate_public_ip_address" {
  type        = bool
  description = "Public IPを付与するか（NAT Gatewayなしでインターネット経由でSSMに接続するため）"
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "user_data" {
  type        = string
  description = "起動時に実行するスクリプト（null なら指定なし）"
  default     = null
}

variable "user_data_replace_on_change" {
  type        = bool
  description = "user_data の変更時にインスタンスを作り直すか"
  default     = true
}