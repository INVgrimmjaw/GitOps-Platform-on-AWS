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

# A known ARN makes the trust policies readable during plan.
override_resource {
  target          = aws_iam_openid_connect_provider.github
  override_during = plan
  values          = { arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" }
}

variables {
  name            = "test"
  cluster_name    = "test"
  github          = { owner = "octo-org", repository = "octo-repo", owner_id = 123456, repository_id = 456789 }
  repository_arns = { api = "arn:aws:ecr:ap-south-1:111122223333:repository/p/api", web = "arn:aws:ecr:ap-south-1:111122223333:repository/p/web" }
  bucket_arns     = { logs = "arn:aws:s3:::test-logs", backups = "arn:aws:s3:::test-backups" }
  state           = { bucket_arn = "arn:aws:s3:::test-state", kms_key_arn = "arn:aws:kms:ap-south-1:111122223333:key/abc" }
  secret_prefix   = "platform/dev"
}

run "github_trust_uses_immutable_ids" {
  command = plan
  assert {
    condition     = jsondecode(aws_iam_role.github["publish"].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:octo-org@123456/octo-repo@456789:ref:refs/heads/main"
    error_message = "Only the main branch of this repository may publish."
  }
  assert {
    condition     = jsondecode(aws_iam_role.github["plan"].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:octo-org@123456/octo-repo@456789:environment:aws-plan"
    error_message = "Only the reviewed environment may plan."
  }
}

run "github_trust_without_ids" {
  command = plan
  variables {
    github = { owner = "octo-org", repository = "octo-repo" }
  }
  assert {
    condition     = jsondecode(aws_iam_role.github["publish"].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:octo-org/octo-repo:ref:refs/heads/main"
    error_message = "Older repositories use the subject without IDs."
  }
}

run "no_wildcard_resources_on_writes" {
  command = plan
  assert {
    condition = alltrue(flatten([
      for role in aws_iam_role_policy.pod : [
        for s in jsondecode(role.policy).Statement :
        !contains(flatten([s.Resource]), "*") || alltrue([for a in flatten([s.Action]) : startswith(a, "ec2:Describe") || a == "ecr:GetAuthorizationToken"])
      ]
    ]))
    error_message = "A pod role may use resource * only for actions that AWS cannot limit."
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.pod["external-secrets"].policy).Statement[0].Resource == "arn:aws:secretsmanager:ap-south-1:111122223333:secret:platform/dev/*"
    error_message = "External Secrets may read only the platform prefix."
  }
  assert {
    condition     = alltrue([for a in jsondecode(aws_iam_role_policy.publish.policy).Statement[1].Action : !startswith(a, "ecr:Delete") && !startswith(a, "ecr:BatchDelete")])
    error_message = "CI must not be able to delete images."
  }
}

run "rejects_wildcard_repository" {
  command = plan
  variables {
    github = { owner = "octo-org", repository = "*" }
  }
  expect_failures = [var.github]
}

run "rejects_half_of_the_ids" {
  command = plan
  variables {
    github = { owner = "octo-org", repository = "octo-repo", owner_id = 1 }
  }
  expect_failures = [var.github]
}
