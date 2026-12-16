output "function_name" {
  value = module.lambda.function_name
}

output "log_group_name" {
  value = module.lambda.log_group_name
}

output "role_name" {
  value = module.lambda.role_name
}

output "queue_url" {
  value = module.sqs.queue_url
}

output "queue_arn" {
  value = module.sqs.queue_arn
}

output "dlq_url" {
  value = module.sqs.dlq_url
}

output "dlq_arn" {
  value = module.sqs.dlq_arn
}

output "event_source_mapping_uuid" {
  value = module.trigger.uuid
}