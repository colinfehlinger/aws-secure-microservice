variable "secret_arn" {
  description = "ARN of the Secrets Manager secret the task role can read"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository for GitHub Actions push access"
  type        = string
}

variable "github_repo" {
  description = "GitHub repo in the form owner/repo (e.g. my-org/my-app)"
  type        = string
}

variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
