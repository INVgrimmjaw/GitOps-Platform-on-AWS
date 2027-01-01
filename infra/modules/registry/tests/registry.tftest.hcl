# No AWS account is used: plans run with fake credentials and every API lookup is overridden.
provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

variables {
  name         = "test"
  repositories = ["api", "web"]
}

run "immutable_and_scanned" {
  command = plan
  assert {
    condition     = length(aws_ecr_repository.this) == 2 && alltrue([for r in aws_ecr_repository.this : r.image_tag_mutability == "IMMUTABLE"])
    error_message = "Tags must be immutable."
  }
  assert {
    condition     = alltrue([for r in aws_ecr_repository.this : r.image_scanning_configuration[0].scan_on_push])
    error_message = "Images must be scanned on push."
  }
  assert {
    condition     = alltrue([for p in aws_ecr_lifecycle_policy.this : !strcontains(p.policy, "untagged")])
    error_message = "Expiring untagged artifacts would delete image signatures."
  }
}
