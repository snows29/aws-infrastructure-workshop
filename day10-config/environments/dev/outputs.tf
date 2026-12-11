output "target_bucket_id" {
  value = module.target_bucket.bucket_id
}

output "delivery_bucket_id" {
  value = module.delivery_bucket.bucket_id
}

output "config_recorder_name" {
  value = module.config.recorder_name
}

output "delivery_channel_name" {
  value = module.config.delivery_channel_name
}

output "rule_versioning_name" {
  value = module.config.rule_names["s3-versioning-enabled"]
}

output "rule_ssl_name" {
  value = module.config.rule_names["s3-ssl-requests-only"]
}