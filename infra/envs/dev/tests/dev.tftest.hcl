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
  target = data.aws_availability_zones.available
  values = { names = ["ap-south-1a", "ap-south-1b", "ap-south-1c"] }
}
override_data {
  target = module.cluster.data.aws_eks_addon_version.this
  values = { version = "v1.0.0-eksbuild.1" }
}
override_data {
  target = module.storage.data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}
override_data {
  target = module.identity.data.aws_caller_identity.current
  values = { account_id = "111122223333" }
}

variables {
  api_allowed_cidrs    = ["203.0.113.10/32"]
  admin_principal_arns = { me = "arn:aws:iam::111122223333:user/me" }
  github               = { owner = "octo-org", repository = "octo-repo", owner_id = 123456, repository_id = 456789 }
  state                = { bucket_arn = "arn:aws:s3:::test-state", kms_key_arn = "arn:aws:kms:ap-south-1:111122223333:key/abc" }
}

run "whole_environment_plans" {
  command = plan
  assert {
    condition     = output.cluster_name == "gitops-platform-dev"
    error_message = "Unexpected cluster name."
  }
  assert {
    condition     = aws_secretsmanager_secret.sample_api.name == "gitops-platform/dev/sample-api"
    error_message = "The secret must be under the prefix that External Secrets may read."
  }
}
