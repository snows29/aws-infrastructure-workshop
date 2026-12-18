variable "name" {
  type        = string
  description = "Lambda関数名（IAMロール名は「<name>-exec」になる）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,59}$", var.name))
    error_message = "name は英数字・ハイフン・アンダースコアで1〜59文字にすること。"
  }
}

variable "source_dir" {
  type        = string
  description = "デプロイパッケージに含めるソースディレクトリ（zipの直下に配置される）"
}

variable "handler" {
  type        = string
  description = "ハンドラー（<ファイル名>.<関数名>）"
  default     = "lambda_function.lambda_handler"
}

variable "runtime" {
  type        = string
  description = "ランタイム識別子（Pythonのみ）"
  default     = "python3.13"

  validation {
    condition     = can(regex("^python3\\.[0-9]+$", var.runtime))
    error_message = "runtime は python3.x の形式で指定すること。"
  }
}

variable "architecture" {
  type        = string
  description = "命令セットアーキテクチャ（arm64 / x86_64）"
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "x86_64"], var.architecture)
    error_message = "architecture は arm64 または x86_64 を指定すること。"
  }
}

variable "timeout" {
  type        = number
  description = "タイムアウト秒数（1〜900）"
  default     = 10

  validation {
    condition     = var.timeout >= 1 && var.timeout <= 900
    error_message = "timeout は1以上900以下を指定すること。"
  }
}

variable "memory_size" {
  type        = number
  description = "メモリサイズ（MB、128〜10240）"
  default     = 128

  validation {
    condition     = var.memory_size >= 128 && var.memory_size <= 10240
    error_message = "memory_size は128以上10240以下を指定すること。"
  }
}

variable "environment_variables" {
  type        = map(string)
  description = "Lambda関数の環境変数"
  default     = {}
}

variable "log_retention_in_days" {
  type        = number
  description = "Log Groupの保持日数（無期限は不可）"
  default     = 30

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.log_retention_in_days
    )
    error_message = "log_retention_in_days はCloudWatch Logsで指定可能な値にすること。"
  }
}

variable "enable_extra_policy" {
  type        = bool
  description = "追加のインラインポリシー（extra_policy_json）を実行ロールに付与するか（plan時点で確定する値を指定すること）"
  default     = false
}

variable "extra_policy_json" {
  type        = string
  description = "実行ロールに追加するインラインポリシー（JSON）。enable_extra_policy が true のときに使う"
  default     = null

  validation {
    condition     = var.extra_policy_json == null || can(jsondecode(var.extra_policy_json))
    error_message = "extra_policy_json は有効なJSONにすること。"
  }
}

variable "tags" {
  type        = map(string)
  description = "リソースに付与する追加タグ"
  default     = {}
}