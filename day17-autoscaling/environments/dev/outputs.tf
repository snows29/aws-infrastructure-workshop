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

output "asg_name" {
  value = module.web.asg_name
}

output "launch_template_id" {
  value = module.web.launch_template_id
}

output "web_security_group_id" {
  value = module.web.security_group_id
}

output "scale_out_policy_arn" {
  value = module.web.scale_out_policy_arn
}

output "scale_in_policy_arn" {
  value = module.web.scale_in_policy_arn
}