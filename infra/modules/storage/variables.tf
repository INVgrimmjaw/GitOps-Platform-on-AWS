variable "name" {
  type = string
}

variable "buckets" {
  type = map(object({ expire_days = number }))
}

variable "force_destroy" {
  description = "Delete buckets even if they still contain objects."
  type        = bool
  default     = false
}
