variable "name" {
  type        = string
  description = "ステートマシン名（IAMロール名は「<name>-sfn」になる）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,59}$", var.name))
    error_message = "name は英数字・ハイフン・アンダースコアで1〜59文字にすること。"
  }
}

variable "definition" {
  type        = string
  description = "ステートマシンの定義（ASLのJSON文字列）"

  validation {
    condition     = can(jsondecode(var.definition))
    error_message = "definition は有効なJSONにすること。"
  }
}

variable "lambda_function_arns" {
  type        = list(string)
  description = "ステートマシンから呼び出すLambda関数のARN（実行ロールにInvokeFunctionを許可する。1つ以上）"

  validation {
    condition     = length(var.lambda_function_arns) >= 1
    error_message = "lambda_function_arns は1つ以上指定すること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "リソースに付与する追加タグ"
  default     = {}
}