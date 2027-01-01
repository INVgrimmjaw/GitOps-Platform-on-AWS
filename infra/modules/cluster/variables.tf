variable "name" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "api_allowed_cidrs" {
  description = "Public ranges that may reach the Kubernetes API. An empty list makes the API private only."
  type        = list(string)
  validation {
    condition     = alltrue([for cidr in var.api_allowed_cidrs : can(cidrhost(cidr, 0)) && try(tonumber(split("/", cidr)[1]) >= 24, false)])
    error_message = "List only narrow IPv4 ranges (/24 or smaller). The API must never be open to the internet."
  }
}

variable "admin_principal_arns" {
  description = "IAM principals with cluster-admin rights, by a static label."
  type        = map(string)
}

variable "node_instance_types" {
  type = list(string)
}

variable "node_capacity_type" {
  type = string
  validation {
    condition     = contains(["SPOT", "ON_DEMAND"], var.node_capacity_type)
    error_message = "Use SPOT or ON_DEMAND."
  }
}

variable "node_count" {
  type = object({ min = number, desired = number, max = number })
}

variable "node_disk_gib" {
  type    = number
  default = 30
}

variable "log_retention_days" {
  type    = number
  default = 7
}

variable "tags" {
  description = "Tags for instances and volumes, which provider default tags do not reach through a launch template."
  type        = map(string)
  default     = {}
}
