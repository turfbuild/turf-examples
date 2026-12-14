output "issuer_url" {
  description = "The engine's issuer URL (TURF_ENGINE_ISSUER_URL)."
  value       = "https://${local.issuer_host}"
  depends_on  = [aws_iam_openid_connect_provider.turf]
}

output "plan_role_arn" {
  description = "The fleet's plan_role_arn."
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "The fleet's apply_role_arn."
  value       = aws_iam_role.apply.arn
}

output "subjects" {
  description = "The token subjects the two roles admit. `open` reports the ones the engine will mint: they must match."
  value       = [for op in ["plan", "apply"] : "${local.subject}:${op}"]
}
