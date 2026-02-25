# ──────────────────────────────────────────────────────────────────────
# Root module  ·  dev environment
# ──────────────────────────────────────────────────────────────────────

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # ⚠️  After running scripts/bootstrap.sh, uncomment this block and
  #     fill in the bucket / dynamodb_table names printed by the script.
  #
  # backend "s3" {
  #   bucket         = "REPLACE-WITH-BOOTSTRAP-BUCKET-NAME"
  #   key            = "dev/terraform.tfstate"
  #   region         = "us-east-1"
  #   dynamodb_table = "REPLACE-WITH-BOOTSTRAP-LOCK-TABLE"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.tags
  }
}

locals {
  tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ── Networking ────────────────────────────────────────────────────────
module "vpc" {
  source       = "../../modules/vpc"
  vpc_cidr     = var.vpc_cidr
  project_name = var.project_name
  environment  = var.environment
  tags         = local.tags
}

# ── Security Groups ──────────────────────────────────────────────────
module "security_groups" {
  source       = "../../modules/security-groups"
  vpc_id       = module.vpc.vpc_id
  app_port     = var.app_port
  allowed_cidr = var.allowed_cidr
  project_name = var.project_name
  environment  = var.environment
  tags         = local.tags
}

# ── ECR ──────────────────────────────────────────────────────────────
module "ecr" {
  source       = "../../modules/ecr"
  project_name = var.project_name
  environment  = var.environment
  tags         = local.tags
}

# ── Secrets Manager ──────────────────────────────────────────────────
module "secrets" {
  source       = "../../modules/secrets"
  project_name = var.project_name
  environment  = var.environment
  tags         = local.tags
}

# ── IAM Roles ────────────────────────────────────────────────────────
module "iam" {
  source             = "../../modules/iam"
  secret_arn         = module.secrets.secret_arn
  ecr_repository_arn = module.ecr.repository_arn
  github_repo        = var.github_repo
  project_name       = var.project_name
  environment        = var.environment
  tags               = local.tags
}

# ── CloudWatch Log Group (created here to avoid circular deps) ────────
resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.project_name}-${var.environment}"
  retention_in_days = 30
  tags              = merge(local.tags, { Name = "${var.project_name}-${var.environment}-logs" })
}

# ── ALB ──────────────────────────────────────────────────────────────
module "alb" {
  source            = "../../modules/alb"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  alb_sg_id         = module.security_groups.alb_sg_id
  app_port          = var.app_port
  project_name      = var.project_name
  environment       = var.environment
  tags              = local.tags
}

# ── CloudWatch ───────────────────────────────────────────────────────
module "cloudwatch" {
  source                  = "../../modules/cloudwatch"
  alb_arn_suffix          = module.alb.alb_arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  ecs_cluster_name        = module.ecs.cluster_name
  ecs_service_name        = module.ecs.service_name
  project_name            = var.project_name
  environment             = var.environment
  tags                    = local.tags
}

# ── ECS Fargate ──────────────────────────────────────────────────────
module "ecs" {
  source             = "../../modules/ecs"
  ecr_repository_url = module.ecr.repository_url
  private_subnet_ids = module.vpc.private_subnet_ids
  ecs_sg_id          = module.security_groups.ecs_sg_id
  target_group_arn   = module.alb.target_group_arn
  execution_role_arn = module.iam.execution_role_arn
  task_role_arn      = module.iam.task_role_arn
  log_group_name     = aws_cloudwatch_log_group.ecs.name
  secret_name        = module.secrets.secret_name
  app_port           = var.app_port
  aws_region         = var.aws_region
  project_name       = var.project_name
  environment        = var.environment
  tags               = local.tags
}
