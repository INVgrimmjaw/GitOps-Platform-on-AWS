# No AWS account is used: plans run with fake credentials and every API lookup is overridden.
provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}

variables {
  name    = "test"
  buckets = { logs = { expire_days = 14 }, backups = { expire_days = 30 } }
}

run "private_buckets" {
  command = plan
  assert {
    condition     = alltrue([for b in aws_s3_bucket_public_access_block.this : b.block_public_acls && b.block_public_policy && b.ignore_public_acls && b.restrict_public_buckets])
    error_message = "All public access must be blocked."
  }
  assert {
    condition     = length(aws_s3_bucket_policy.this) == 2 && aws_s3_bucket.this["backups"].bucket == "test-backups-111122223333"
    error_message = "Each bucket needs the TLS-only policy and an account-unique name."
  }
}
