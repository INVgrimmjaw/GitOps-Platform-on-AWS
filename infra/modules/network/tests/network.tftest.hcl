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
  name = "test"
  azs  = ["ap-south-1a", "ap-south-1b"]
}

run "private_by_default" {
  command = plan
  assert {
    condition     = alltrue([for s in aws_subnet.public : s.map_public_ip_on_launch == false])
    error_message = "Instances must not get public addresses automatically."
  }
  assert {
    condition     = aws_route.public_internet.destination_cidr_block == "0.0.0.0/0" && length(aws_route.private_nat) == 2
    error_message = "Private subnets must leave through NAT, public ones through the internet gateway."
  }
  assert {
    condition     = length(distinct(concat([for s in aws_subnet.private : s.cidr_block], [for s in aws_subnet.public : s.cidr_block]))) == 4
    error_message = "Subnet ranges must be different."
  }
}

run "one_nat_gateway_when_cheap" {
  command = plan
  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "single_nat_gateway must create exactly one gateway."
  }
}

run "one_nat_gateway_per_zone_when_resilient" {
  command = plan
  variables {
    single_nat_gateway = false
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 2
    error_message = "Each zone needs its own gateway."
  }
}

run "rejects_one_zone" {
  command = plan
  variables {
    azs = ["ap-south-1a"]
  }
  expect_failures = [var.azs]
}
