output "role_arn" {
  description = "ARN of the role. Paste it into the Distroproof panel to connect the account."
  value       = aws_iam_role.distroproof.arn
}

output "role_name" {
  description = "Name of the role."
  value       = aws_iam_role.distroproof.name
}

output "oidc_provider_arn" {
  description = "ARN of the OIDC provider the role trusts (created by this module or already in the account)."
  value       = local.oidc_provider_arn
}
