output "backend_config" {
  description = "Contents for infra/envs/dev/backend.hcl (not committed: the bucket name contains the account ID)."
  value       = <<-EOT
    bucket     = "${aws_s3_bucket.state.id}"
    key        = "envs/dev/terraform.tfstate"
    region     = "${var.region}"
    kms_key_id = "${aws_kms_key.state.arn}"
  EOT
}

output "state_bucket_arn" {
  value = aws_s3_bucket.state.arn
}

output "state_kms_key_arn" {
  value = aws_kms_key.state.arn
}
