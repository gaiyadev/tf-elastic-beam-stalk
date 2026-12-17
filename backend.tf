terraform {
  # Bucket, key and region come from backend.tfvars (not committed):
  #   terraform init -backend-config=backend.tfvars
  backend "s3" {
    encrypt      = true
    use_lockfile = true # S3 native locking, no DynamoDB table needed
  }
}
