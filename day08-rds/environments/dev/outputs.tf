output "private_route_table_id" {
  value = module.vpc.private_route_table_id
}

output "instance_id" {
  value = module.ec2.instance_id
}

output "ec2_security_group_id" {
  value = module.ec2.security_group_id
}

output "rds_security_group_id" {
  value = module.rds.security_group_id
}

output "db_instance_id" {
  value = module.rds.db_instance_id
}

output "db_instance_address" {
  value = module.rds.db_instance_address
}

output "db_name" {
  value = module.rds.db_name
}

output "db_master_username" {
  value = module.rds.master_username
}

output "master_user_secret_arn" {
  value = module.rds.master_user_secret_arn
}