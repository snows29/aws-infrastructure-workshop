output "state_machine_arn" {
  value = module.state_machine.state_machine_arn
}

output "state_machine_name" {
  value = module.state_machine.state_machine_name
}

output "sfn_role_name" {
  value = module.state_machine.role_name
}

output "function_name" {
  value = module.lambda.function_name
}

output "log_group_name" {
  value = module.lambda.log_group_name
}

output "lambda_role_name" {
  value = module.lambda.role_name
}