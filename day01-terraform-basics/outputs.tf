output "account_id" {
  value = local.account_id
}

output "bucket_name" {
  value = aws_s3_bucket.this.id
}

output "bucket_arn" {
  value = aws_s3_bucket.this.arn
}

output "role_arn" {
  value = aws_iam_role.s3_rw.arn
}