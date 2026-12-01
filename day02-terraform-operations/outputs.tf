output "bucket_names" {
  value = { for k, b in aws_s3_bucket.this : k => b.id }
}

output "protected_bucket_name" {
  value = aws_s3_bucket.protected.id
}

output "role_name" {
  value = aws_iam_role.reader.name
}