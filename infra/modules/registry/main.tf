terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 6.75" }
  }
}

resource "aws_ecr_repository" "this" {
  for_each = toset(var.repositories)
  name     = "${var.name}/${each.key}"
  # A tag can never be moved to another image.
  image_tag_mutability = "IMMUTABLE"
  # Allows terraform destroy to leave nothing billable behind.
  force_delete = var.force_delete

  image_scanning_configuration {
    scan_on_push = true
  }
  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Only old release images expire. There is deliberately no "remove untagged" rule: signatures and
# SBOMs are untagged artifacts that refer to an image. Losing the signature of a running image would
# make the admission policy reject its pods the next time they are scheduled.
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the newest ${var.keep_images} release images"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["sha-"]
        countType     = "imageCountMoreThan"
        countNumber   = var.keep_images
      }
      action = { type = "expire" }
    }]
  })
}
