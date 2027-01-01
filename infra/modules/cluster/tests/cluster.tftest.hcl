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
  target = data.aws_eks_addon_version.this
  values = { version = "v1.0.0-eksbuild.1" }
}

variables {
  name                 = "test"
  kubernetes_version   = "1.37"
  private_subnet_ids   = ["subnet-a", "subnet-b"]
  api_allowed_cidrs    = ["203.0.113.10/32"]
  admin_principal_arns = { me = "arn:aws:iam::111122223333:user/me" }
  node_instance_types  = ["t3a.large"]
  node_capacity_type   = "SPOT"
  node_count           = { min = 2, desired = 2, max = 3 }
}

run "secure_defaults" {
  command = plan
  assert {
    condition     = tolist(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == tolist(["203.0.113.10/32"])
    error_message = "The API must only accept the listed ranges."
  }
  assert {
    condition     = aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions == false
    error_message = "Cluster access must come only from explicit access entries."
  }
  assert {
    condition     = contains(aws_eks_cluster.this.encryption_config[0].resources, "secrets")
    error_message = "Kubernetes secrets must be encrypted with a customer key."
  }
  assert {
    condition     = aws_launch_template.node.metadata_options[0].http_tokens == "required" && aws_launch_template.node.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Pods must not be able to use the node role through instance metadata."
  }
  assert {
    condition     = jsondecode(aws_eks_addon.before_nodes["vpc-cni"].configuration_values).enableNetworkPolicy == "true"
    error_message = "Network policies must be enforced, not only accepted."
  }
  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    error_message = "Extended support costs more and must not start silently."
  }
}

run "private_api_without_ranges" {
  command = plan
  variables {
    api_allowed_cidrs = []
  }
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access == false
    error_message = "Without allowed ranges, the API must be private."
  }
}

run "rejects_open_api" {
  command = plan
  variables {
    api_allowed_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.api_allowed_cidrs]
}

run "rejects_wide_range" {
  command = plan
  variables {
    api_allowed_cidrs = ["10.0.0.0/8"]
  }
  expect_failures = [var.api_allowed_cidrs]
}
