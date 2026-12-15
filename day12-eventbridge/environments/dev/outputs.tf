output "function_name" {
  value = module.lambda.function_name
}

output "function_arn" {
  value = module.lambda.function_arn
}

output "log_group_name" {
  value = module.lambda.log_group_name
}

output "schedule_name" {
  value = module.scheduler.schedule_name
}

output "schedule_group_name" {
  value = module.scheduler.schedule_group_name
}

output "schedule_group_arn" {
  value = module.scheduler.schedule_group_arn
}

output "scheduler_role_name" {
  value = module.scheduler.role_name
}