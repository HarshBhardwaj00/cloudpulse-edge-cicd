output "environment" {
  description = "Active Terraform Workspace Environment"
  value       = terraform.workspace
}

output "s3_bucket_name" {
  description = "S3 Bucket Name for GitHub Actions Sync"
  value       = aws_s3_bucket.site_bucket.id
}

output "live_website_url" {
  description = "Live S3 Static Website Endpoint URL"
  value       = "http://${aws_s3_bucket_website_configuration.site_website.website_endpoint}"
}