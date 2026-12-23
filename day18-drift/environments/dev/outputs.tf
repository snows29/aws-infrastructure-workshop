output "vpc_id" {
  value = module.vpc.vpc_id
}

output "internet_gateway_id" {
  value = module.vpc.internet_gateway_id
}

output "public_route_table_id" {
  value = module.vpc.public_route_table_id
}

output "security_group_id" {
  value = module.web_sg.security_group_id
}

output "bucket_id" {
  value = module.data_bucket.bucket_id
}

output "policy_arn" {
  value = module.s3_read_policy.policy_arn
}