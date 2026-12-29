output "environment" {
  description = "Active Terraform Workspace Environment"
  value       = terraform.workspace
}

output "s3_bucket_name" {
  description = "S3 Bucket Name for GitHub Actions Sync"
  value       = aws_s3_bucket.site_bucket.id
}

output "website_endpoint" {
  description = "Live S3 Static Website Hosting HTTP Endpoint"
  value       = "http://${aws_s3_bucket_website_configuration.site_website.website_endpoint}"
}
