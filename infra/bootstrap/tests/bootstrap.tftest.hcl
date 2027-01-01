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
  budget_email = "owner@example.com"
}

run "budget_and_state" {
  command = plan
  assert {
    condition     = length(aws_budgets_budget.monthly.notification) == 4
    error_message = "Alerts are expected at 50, 80 and 100 percent, and on the forecast."
  }
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled" && aws_s3_bucket_public_access_block.state.restrict_public_buckets
    error_message = "The state bucket must be versioned and private."
  }
}

run "rejects_bad_email" {
  command = plan
  variables {
    budget_email = "nobody"
  }
  expect_failures = [var.budget_email]
}
