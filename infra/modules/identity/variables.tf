variable "name" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "github" {
  description = <<-EOT
    The only repository that may assume the GitHub roles. Set owner_id and repository_id for a
    repository created after 2026-07-15: gh api repos/OWNER/REPO --jq '.owner.id, .id'
  EOT
  type = object({
    owner            = string
    repository       = string
    owner_id         = optional(number)
    repository_id    = optional(number)
    branch           = optional(string, "main")
    plan_environment = optional(string, "aws-plan")
  })
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.github.owner)) && can(regex("^[A-Za-z0-9._-]+$", var.github.repository))
    error_message = "Use plain owner and repository names, without wildcards."
  }
  validation {
    condition     = (var.github.owner_id == null) == (var.github.repository_id == null)
    error_message = "Set both owner_id and repository_id, or neither."
  }
}

variable "repository_arns" {
  type = map(string)
}

variable "bucket_arns" {
  description = "Must contain the keys logs and backups."
  type        = map(string)
}

variable "state" {
  type = object({ bucket_arn = string, kms_key_arn = string })
}

variable "secret_prefix" {
  description = "Secrets Manager prefix that External Secrets may read."
  type        = string
}
