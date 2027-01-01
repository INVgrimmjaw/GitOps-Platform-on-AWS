variable "name" {
  type    = string
  default = "gitops-platform-dev"
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "kubernetes_version" {
  description = "Same minor version as the local kind cluster (scripts/lib/versions.sh)."
  type        = string
  default     = "1.37"
}

variable "api_allowed_cidrs" {
  description = "Your public address as a /32. Find it with: curl https://checkip.amazonaws.com"
  type        = list(string)
}

variable "admin_principal_arns" {
  description = "IAM roles or users that administer the cluster, for example { me = \"arn:aws:iam::...:user/me\" }."
  type        = map(string)
  validation {
    condition     = length(var.admin_principal_arns) > 0
    error_message = "Name at least one administrator, or nobody can enter the cluster."
  }
}

variable "github" {
  description = "See modules/identity."
  type = object({
    owner         = string
    repository    = string
    owner_id      = optional(number)
    repository_id = optional(number)
  })
}

variable "state" {
  description = "From the outputs of infra/bootstrap."
  type        = object({ bucket_arn = string, kms_key_arn = string })
}

variable "node_capacity_type" {
  description = "SPOT is cheaper, but AWS can reclaim a node with two minutes of notice."
  type        = string
  default     = "SPOT"
}

variable "node_instance_types" {
  description = "Several similar types make Spot capacity easier to get."
  type        = list(string)
  default     = ["t3a.large", "t3.large", "m6a.large"]
}

variable "node_count" {
  type    = object({ min = number, desired = number, max = number })
  default = { min = 2, desired = 2, max = 3 }
}
