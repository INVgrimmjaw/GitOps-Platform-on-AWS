output "github_role_arns" {
  value = { for key, role in aws_iam_role.github : key => role.arn }
}
