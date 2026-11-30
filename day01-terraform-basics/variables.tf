variable "aws_region" {
  type        = string
  description = "デプロイ先リージョン"
  default     = "ap-northeast-1"
}

variable "aws_profile" {
  type        = string
  description = "使用するAWS CLIプロファイル名（nullなら環境変数・デフォルトの解決順に従う）"
  default     = null
}

variable "name_prefix" {
  type        = string
  description = "リソース名のプレフィックス"
  default     = "rehab-day01"
}

variable "force_destroy_bucket" {
  type        = bool
  description = "trueの場合、オブジェクトが残っていてもDestroyでバケットを削除する"
  default     = true
}