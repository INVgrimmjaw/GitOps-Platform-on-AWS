variable "name" {
  type = string
}

variable "cidr" {
  description = "VPC range. Must be a /16: the subnet layout depends on it."
  type        = string
  default     = "10.40.0.0/16"
  validation {
    condition     = can(cidrhost(var.cidr, 0)) && endswith(var.cidr, "/16")
    error_message = "Use a valid /16 range."
  }
}

variable "azs" {
  description = "Availability zones. EKS needs at least two."
  type        = list(string)
  validation {
    condition     = length(var.azs) >= 2 && length(var.azs) <= 4 && length(distinct(var.azs)) == length(var.azs)
    error_message = "Use two to four different zones."
  }
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all zones: cheaper, but one zone failure stops outbound traffic."
  type        = bool
  default     = true
}
