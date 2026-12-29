output "environment" {
  description = "Active Terraform Workspace Environment"
  value       = terraform.workspace
}

output "s3_bucket_name" {
  description = "S3 Bucket Name for GitHub Actions Sync"
  value       = aws_s3_bucket.site_bucket.id
}

output "cloudfront_distribution_id" {
  description = "CloudFront Distribution ID for cache invalidation"
  value       = aws_cloudfront_distribution.site_cdn.id
}

output "live_https_url" {
  description = "Live CloudFront HTTPS Distribution URL"
  value       = "https://${aws_cloudfront_distribution.site_cdn.domain_name}"
}