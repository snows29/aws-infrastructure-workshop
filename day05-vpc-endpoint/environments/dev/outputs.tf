output "vpc_id" {
  value = module.vpc.vpc_id
}

output "private_route_table_id" {
  value = module.vpc.private_route_table_id
}

output "instance_id" {
  value = module.ec2.instance_id
}

output "security_group_id" {
  value = module.ec2.security_group_id
}

output "s3_endpoint_id" {
  value = module.vpc_endpoints.s3_endpoint_id
}

output "interface_endpoint_ids" {
  value = module.vpc_endpoints.interface_endpoint_ids
}

output "endpoint_security_group_id" {
  value = module.vpc_endpoints.endpoint_security_group_id
}