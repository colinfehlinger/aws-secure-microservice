# AWS Secure Microservice DevOps Project

Production-grade microservice deployed to **AWS ECS Fargate** with full
infrastructure-as-code (Terraform), CI/CD (GitHub Actions), and observability
(CloudWatch).

## Architecture

```
GitHub Actions (OIDC) ──► ECR ──► ECS Fargate (2 tasks, private subnets)
                                        │
Internet ──► ALB (public subnets) ──────┘
                                        │
                              Secrets Manager (GREETING)
```

**Networking**: VPC with 2 AZs, public subnets (ALB + NAT GW), private subnets
(ECS tasks). Tasks reach the internet via NAT Gateway for pulling images and
calling AWS APIs.

---

## Prerequisites

| Tool | Version |
|------|---------|
| AWS CLI | v2 |
| Terraform | >= 1.5 |
| Docker | any recent |
| Node.js | 20+ (for local dev) |
| GitHub account | with a repo for this project |

You need an **AWS account** with permissions to create VPCs, ECS, IAM roles,
Secrets Manager, ALBs, CloudWatch, ECR, S3, and DynamoDB.

---

## Quick Start

### 1. Clone and configure

```bash
git clone https://github.com/YOUR_USER/aws-secure-microservice.git
cd aws-secure-microservice
```

Edit `infra/terraform/envs/dev/terraform.tfvars`:
- Set `github_repo` to your GitHub `owner/repo`
- Optionally restrict `allowed_cidr` to your IP

### 2. Bootstrap Terraform backend

```bash
# Make sure AWS CLI is configured (aws configure)
bash scripts/bootstrap.sh
```

The script creates an S3 bucket + DynamoDB table with random suffixes and
prints the names. Open `infra/terraform/envs/dev/main.tf`, **uncomment** the
`backend "s3"` block, and fill in the bucket and table names.

### 3. Deploy infrastructure

```bash
cd infra/terraform/envs/dev
terraform init
terraform plan        # review changes
terraform apply       # type "yes"
```

Note the outputs:
- `alb_dns_name` – your app URL
- `ecr_repository_url` – where images are pushed
- `github_actions_role_arn` – add this as a GitHub secret

### 4. Push an initial Docker image

The ECS service needs at least one image in ECR to start. Push one manually
the first time:

```bash
# Get values from Terraform output
ECR_URL=$(terraform output -raw ecr_repository_url)
AWS_REGION=$(terraform output -raw 2>/dev/null || echo "us-east-1")

# Login to ECR
aws ecr get-login-password --region $AWS_REGION | \
  docker login --username AWS --password-stdin "$ECR_URL"

# Build and push
cd ../../../../app
docker build -t "$ECR_URL:latest" .
docker push "$ECR_URL:latest"
```

### 5. Update the secret (optional)

Terraform creates a default greeting. To change it:

```bash
aws secretsmanager update-secret \
  --secret-id "dev/secure-microservice/app" \
  --secret-string '{"GREETING": "Hello from my portfolio project!"}'
```

### 6. Configure GitHub Actions

Add one repository secret in **Settings → Secrets and variables → Actions**:

| Secret name | Value |
|-------------|-------|
| `AWS_DEPLOY_ROLE_ARN` | The `github_actions_role_arn` from Terraform output |

### 7. Push to main to trigger CI/CD

```bash
git add . && git commit -m "Initial deploy" && git push origin main
```

The workflow will: run tests → build image → push to ECR → deploy to ECS →
wait for stability → rollback on failure.

### 8. Verify

```bash
curl http://<ALB_DNS_NAME>/health
# {"status":"healthy"}

curl http://<ALB_DNS_NAME>/
# {"message":"Hello from ECS Fargate!","service":"secure-microservice"}
```

---

## Project Structure

```
├── app/
│   ├── src/server.js         # Express app with / and /health
│   ├── tests/server.test.js  # Jest tests
│   ├── Dockerfile            # Multi-stage build
│   └── package.json
├── infra/terraform/
│   ├── modules/
│   │   ├── vpc/              # VPC, subnets, IGW, NAT, route tables
│   │   ├── security-groups/  # ALB SG (public) + ECS SG (ALB-only)
│   │   ├── ecr/              # Container registry + lifecycle policy
│   │   ├── ecs/              # Cluster, task definition, Fargate service
│   │   ├── alb/              # Load balancer, target group, listener
│   │   ├── cloudwatch/       # Log group + 4 metric alarms
│   │   ├── secrets/          # Secrets Manager secret
│   │   └── iam/              # Execution role, task role, GH OIDC role
│   └── envs/dev/             # Root module for dev environment
├── .github/workflows/
│   └── ci-cd.yml             # Test → Build → Push → Deploy → Rollback
├── scripts/
│   ├── bootstrap.sh          # Create S3 + DynamoDB for TF backend
│   └── destroy.sh            # Terraform destroy wrapper
└── README.md
```

---

## Teardown

```bash
# Destroy all AWS resources
bash scripts/destroy.sh

# Then manually delete the backend (S3 bucket + DynamoDB table)
aws s3 rb s3://YOUR-BUCKET-NAME --force
aws dynamodb delete-table --table-name YOUR-TABLE-NAME
```

---

## Troubleshooting

### ECS tasks fail health checks

- **Check logs**: `aws logs tail /ecs/secure-microservice-dev --follow`
- **Verify the image exists** in ECR (tasks can't start without one)
- **Security group**: ECS SG must allow inbound on port 3000 from the ALB SG
- **Health check path**: Must be `/health` returning HTTP 200

### NAT Gateway issues (tasks can't pull images)

- Verify NAT Gateway is in a **public** subnet with an Elastic IP
- Verify the private subnet route table has `0.0.0.0/0 → NAT GW`
- NAT GW takes 1-2 minutes to become available after creation

### IAM / permissions errors

- **ECS execution role** needs `AmazonECSTaskExecutionRolePolicy` (pulls
  images, writes logs)
- **ECS task role** needs `secretsmanager:GetSecretValue` on the specific
  secret ARN
- **GitHub Actions role** needs ECR push, ECS deploy, and `iam:PassRole`
  permissions
- Double-check the OIDC trust condition matches your repo and branch

### GitHub Actions workflow fails

- Ensure `AWS_DEPLOY_ROLE_ARN` secret is set correctly
- OIDC trust is scoped to `repo:owner/repo:ref:refs/heads/main` — pushes to
  other branches won't have permission (by design)
- First run will fail if no image exists in ECR yet — push one manually first

### Terraform state lock errors

- If a previous `terraform apply` was interrupted, the DynamoDB lock may be
  stuck. Force-unlock with `terraform force-unlock LOCK_ID`

---

## What This Demonstrates

- **Terraform IaC** — Modular, reusable infrastructure definitions with remote
  state (S3 + DynamoDB locking)
- **ECS Fargate** — Serverless container orchestration with zero EC2 management
- **Secure Networking** — VPC with public/private subnet separation, NAT
  Gateway for outbound-only internet from private subnets
- **IAM Least Privilege** — Separate execution and task roles, each with only
  the permissions they need; OIDC-based deploy role scoped to a single repo
  and branch
- **CI/CD Pipeline** — Automated test → build → push → deploy with rollback on
  failure, using keyless OIDC authentication (no stored AWS credentials)
- **Secrets Management** — Application secrets stored in AWS Secrets Manager,
  read at runtime with in-memory caching
- **Observability** — CloudWatch log group with 30-day retention, alarms for
  5xx errors, response time, CPU, and memory utilization
- **Container Best Practices** — Multi-stage Docker build, non-root user,
  health checks, image scanning on push, lifecycle policy to limit stored
  images

---

## Cost Estimate (dev)

Running this in `us-east-1` costs roughly **~$35–45/month** (NAT Gateway is
the largest cost at ~$32/month). To save money during development, you can
destroy and recreate as needed with `scripts/destroy.sh` and
`terraform apply`.
