output "queue_url" {
  value = module.sqs.queue_url
}

output "queue_arn" {
  value = module.sqs.queue_arn
}

output "dlq_url" {
  value = module.sqs.dlq_url
}

output "state_machine_arn" {
  value = module.state_machine.state_machine_arn
}

output "producer_function_name" {
  value = module.lambda_producer.function_name
}

output "producer_log_group_name" {
  value = module.lambda_producer.log_group_name
}

output "producer_role_arn" {
  value = module.lambda_producer.role_arn
}

output "consumer_function_name" {
  value = module.lambda_consumer.function_name
}

output "consumer_log_group_name" {
  value = module.lambda_consumer.log_group_name
}

output "consumer_role_name" {
  value = module.lambda_consumer.role_name
}

output "consumer_role_arn" {
  value = module.lambda_consumer.role_arn
}

output "worker_log_group_name" {
  value = module.lambda_worker.log_group_name
}

output "worker_role_arn" {
  value = module.lambda_worker.role_arn
}

output "event_source_mapping_uuid" {
  value = module.trigger.uuid
}

output "schedule_name" {
  value = module.scheduler.schedule_name
}

output "schedule_group_name" {
  value = module.scheduler.schedule_group_name
}