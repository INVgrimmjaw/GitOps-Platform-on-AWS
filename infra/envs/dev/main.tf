data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  # scripts/cloud-down.sh searches for this project tag to find anything left behind.
  tags = { project = "gitops-platform", environment = "dev", managed-by = "terraform" }
}

module "network" {
  source             = "../../modules/network"
  name               = var.name
  azs                = slice(data.aws_availability_zones.available.names, 0, 2)
  single_nat_gateway = true
}

module "cluster" {
  source               = "../../modules/cluster"
  name                 = var.name
  kubernetes_version   = var.kubernetes_version
  private_subnet_ids   = module.network.private_subnet_ids
  api_allowed_cidrs    = var.api_allowed_cidrs
  admin_principal_arns = var.admin_principal_arns
  node_capacity_type   = var.node_capacity_type
  node_instance_types  = var.node_instance_types
  node_count           = var.node_count
  tags                 = local.tags
}

module "registry" {
  source       = "../../modules/registry"
  name         = "gitops-platform"
  repositories = ["api", "web"]
  force_delete = true
}

module "storage" {
  source        = "../../modules/storage"
  name          = var.name
  buckets       = { logs = { expire_days = 14 }, backups = { expire_days = 30 } }
  force_destroy = true
}

module "identity" {
  source          = "../../modules/identity"
  name            = var.name
  cluster_name    = module.cluster.name
  github          = var.github
  repository_arns = module.registry.repository_arns
  bucket_arns     = module.storage.bucket_arns
  state           = var.state
  secret_prefix   = "gitops-platform/dev"
}

# Only the empty container. The value is set outside Terraform, so it never enters the state:
# see runbooks/rotate-secret.md.
resource "aws_secretsmanager_secret" "sample_api" {
  name        = "gitops-platform/dev/sample-api"
  description = "API key of the sample API"
  # 0 lets the name be reused when the environment is created again on the next day.
  recovery_window_in_days = 0
}
