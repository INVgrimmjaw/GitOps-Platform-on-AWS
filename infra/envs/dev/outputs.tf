# No secret values here: outputs are printed in CI logs.

output "cluster_name" {
  value = module.cluster.name
}

output "region" {
  value = var.region
}

output "repository_urls" {
  value = module.registry.repository_urls
}

output "bucket_names" {
  value = module.storage.bucket_names
}

output "github_role_arns" {
  value = module.identity.github_role_arns
}
