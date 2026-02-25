#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# bootstrap.sh  –  Create S3 + DynamoDB for Terraform remote backend
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
PROJECT="secure-microservice"
SUFFIX=$(openssl rand -hex 4)
BUCKET_NAME="${PROJECT}-tfstate-${SUFFIX}"
TABLE_NAME="${PROJECT}-tflock-${SUFFIX}"

echo "=============================================="
echo " Terraform Backend Bootstrap"
echo "=============================================="
echo " Region:         $REGION"
echo " S3 Bucket:      $BUCKET_NAME"
echo " DynamoDB Table: $TABLE_NAME"
echo "=============================================="
echo ""

# ── Create S3 bucket ──────────────────────────────────────────────────
echo "Creating S3 bucket..."
if [ "$REGION" = "us-east-1" ]; then
  aws s3api create-bucket \
    --bucket "$BUCKET_NAME" \
    --region "$REGION"
else
  aws s3api create-bucket \
    --bucket "$BUCKET_NAME" \
    --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION"
fi

aws s3api put-bucket-versioning \
  --bucket "$BUCKET_NAME" \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket "$BUCKET_NAME" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

aws s3api put-public-access-block \
  --bucket "$BUCKET_NAME" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

echo "  ✓ S3 bucket created and configured"

# ── Create DynamoDB table ─────────────────────────────────────────────
echo "Creating DynamoDB lock table..."
aws dynamodb create-table \
  --table-name "$TABLE_NAME" \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region "$REGION" > /dev/null

aws dynamodb wait table-exists --table-name "$TABLE_NAME" --region "$REGION"
echo "  ✓ DynamoDB table created"

# ── Print next steps ──────────────────────────────────────────────────
echo ""
echo "=============================================="
echo " NEXT STEP"
echo "=============================================="
echo ""
echo " Open infra/terraform/envs/dev/main.tf and"
echo " uncomment the backend \"s3\" block, then set:"
echo ""
echo "   bucket         = \"$BUCKET_NAME\""
echo "   dynamodb_table = \"$TABLE_NAME\""
echo "   region         = \"$REGION\""
echo ""
echo " Then run:"
echo "   cd infra/terraform/envs/dev"
echo "   terraform init"
echo "   terraform plan"
echo "   terraform apply"
echo "=============================================="
