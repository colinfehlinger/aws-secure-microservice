# ──────────────────────────────────────────────────────────────────────
# Secrets Manager  ·  Stores the app GREETING secret
# ──────────────────────────────────────────────────────────────────────

resource "aws_secretsmanager_secret" "app" {
  name                    = "${var.environment}/${var.project_name}/app"
  description             = "Application secrets for ${var.project_name}"
  recovery_window_in_days = 0 # allow immediate deletion in dev

  tags = merge(var.tags, { Name = "${var.project_name}-${var.environment}-secret" })
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id
  secret_string = jsonencode({
    GREETING = "Hello from ECS Fargate!"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}
