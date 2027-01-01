variable "name" {
  description = "Project name, used as a prefix."
  type        = string
  default     = "gitops-platform"
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "ap-south-1"
}

variable "budget_limit_usd" {
  description = "Monthly cost that triggers the budget alerts."
  type        = number
  default     = 25
  validation {
    condition     = var.budget_limit_usd > 0
    error_message = "The budget must be more than zero."
  }
}

variable "budget_email" {
  description = "Address that receives the budget alerts."
  type        = string
  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_email))
    error_message = "Enter a valid email address."
  }
}
