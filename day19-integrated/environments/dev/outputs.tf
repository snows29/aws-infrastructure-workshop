output "alb_dns_name" {
  value = module.alb.dns_name
}

output "alb_arn" {
  value = module.alb.alb_arn
}

output "alb_arn_suffix" {
  value = module.alb.alb_arn_suffix
}

output "alb_security_group_id" {
  value = module.alb.security_group_id
}

output "target_group_arn" {
  value = module.alb.target_group_arn
}

output "target_group_arn_suffix" {
  value = module.alb.target_group_arn_suffix
}

output "instance_id" {
  value = module.web.instance_id
}

output "web_security_group_id" {
  value = module.web.security_group_id
}

output "web_role_name" {
  value = module.web.role_name
}

output "bucket_id" {
  value = module.data_bucket.bucket_id
}

output "private_route_table_id" {
  value = module.vpc.private_route_table_id
}

output "alarm_topic_arn" {
  value = module.alarm_topic.topic_arn
}