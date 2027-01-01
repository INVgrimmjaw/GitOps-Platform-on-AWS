variable "name" {
  description = "Repository prefix."
  type        = string
}

variable "repositories" {
  type = list(string)
}

variable "keep_images" {
  description = "Release images to keep per repository. Keep it well above the number of releases between two prod promotions, or the image that prod runs could expire."
  type        = number
  default     = 50
}

variable "force_delete" {
  description = "Delete repositories even if they still contain images."
  type        = bool
  default     = false
}
