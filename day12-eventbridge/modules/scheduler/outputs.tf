output "schedule_name" {
  value = aws_scheduler_schedule.this.name
}

output "schedule_arn" {
  value = aws_scheduler_schedule.this.arn
}

output "schedule_group_name" {
  value = aws_scheduler_schedule_group.this.name
}

output "schedule_group_arn" {
  value = aws_scheduler_schedule_group.this.arn
}

output "role_name" {
  value = aws_iam_role.this.name
}

output "role_arn" {
  value = aws_iam_role.this.arn
}