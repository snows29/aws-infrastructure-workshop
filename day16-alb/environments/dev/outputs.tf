output "alb_dns_name" {
  value = module.alb.dns_name
}

output "alb_arn" {
  value = module.alb.alb_arn
}

output "alb_security_group_id" {
  value = module.alb.security_group_id
}

output "target_group_arn" {
  value = module.alb.target_group_arn
}

output "listener_arn" {
  value = module.alb.listener_arn
}

output "instance_ids" {
  value = { for az, m in module.web : az => m.instance_id }
}

output "instance_security_group_ids" {
  value = { for az, m in module.web : az => m.security_group_id }
}