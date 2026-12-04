output "s3_endpoint_id" {
  value = one(aws_vpc_endpoint.s3[*].id)
}

output "interface_endpoint_ids" {
  value = { for k, e in aws_vpc_endpoint.interface : k => e.id }
}

output "endpoint_security_group_id" {
  value = aws_security_group.endpoints.id
}