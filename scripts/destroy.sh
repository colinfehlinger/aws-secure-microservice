#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# destroy.sh  –  Tear down all infrastructure
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TF_DIR="$SCRIPT_DIR/../infra/terraform/envs/dev"

echo "=============================================="
echo " Destroying Terraform-managed infrastructure"
echo "=============================================="
echo ""

cd "$TF_DIR"
terraform destroy -auto-approve

echo ""
echo "=============================================="
echo " Infrastructure destroyed."
echo ""
echo " To also delete the Terraform backend:"
echo "   1. Empty and delete the S3 state bucket"
echo "   2. Delete the DynamoDB lock table"
echo ""
echo " Example:"
echo "   aws s3 rb s3://BUCKET_NAME --force"
echo "   aws dynamodb delete-table --table-name TABLE_NAME"
echo "=============================================="
