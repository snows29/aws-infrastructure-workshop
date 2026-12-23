output "security_group_id" {
  value = aws_security_group.this.id
}

output "ingress_rule_ids" {
  value = { for k, r in aws_vpc_security_group_ingress_rule.this : k => r.security_group_rule_id }
}