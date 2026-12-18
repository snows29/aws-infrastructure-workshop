variable "name" {
  type        = string
  description = "スケジュール名（Schedule Group名にも使う。IAMロール名は「<name>-scheduler」になる）"

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]{1,54}$", var.name))
    error_message = "name は英数字・ハイフン・アンダースコア・ドットで1〜54文字にすること。"
  }
}

variable "target_function_arn" {
  type        = string
  description = "呼び出すLambda関数のARN"
}

variable "schedule_expression" {
  type        = string
  description = "スケジュール式（rate(...) / cron(...) / at(...)）"
  default     = "rate(1 minute)"

  validation {
    condition     = can(regex("^(rate|cron|at)\\(.+\\)$", var.schedule_expression))
    error_message = "schedule_expression は rate(...)、cron(...)、at(...) のいずれかの形式にすること。"
  }
}

variable "schedule_expression_timezone" {
  type        = string
  description = "cron式・at式で使うタイムゾーン（IANA名。rate式には影響しない）"
  default     = "Asia/Tokyo"
}

variable "state" {
  type        = string
  description = "スケジュールの状態（ENABLED / DISABLED）"
  default     = "ENABLED"

  validation {
    condition     = contains(["ENABLED", "DISABLED"], var.state)
    error_message = "state は ENABLED または DISABLED を指定すること。"
  }
}

variable "input_json" {
  type        = string
  description = "ターゲットに渡す入力（JSON文字列。コンテキスト属性を含められる）"
  default     = "{}"

  validation {
    condition     = can(jsondecode(var.input_json))
    error_message = "input_json は有効なJSONにすること。"
  }
}

variable "maximum_retry_attempts" {
  type        = number
  description = "呼び出し失敗時の最大再試行回数（0〜185）"
  default     = 2

  validation {
    condition     = var.maximum_retry_attempts >= 0 && var.maximum_retry_attempts <= 185
    error_message = "maximum_retry_attempts は0以上185以下を指定すること。"
  }
}

variable "maximum_event_age_in_seconds" {
  type        = number
  description = "未処理イベントを保持する最大秒数（60〜86400）"
  default     = 3600

  validation {
    condition     = var.maximum_event_age_in_seconds >= 60 && var.maximum_event_age_in_seconds <= 86400
    error_message = "maximum_event_age_in_seconds は60以上86400以下を指定すること。"
  }
}

variable "grant_invoke_permission" {
  type        = bool
  description = "実行ロールに lambda:InvokeFunction を付与するか（権限不足の検証用。通常は true）"
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "リソースに付与する追加タグ"
  default     = {}
}