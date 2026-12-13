output "environment" {
  value = terraform.workspace
}

output "s3_bucket_name" {
  value = aws_s3_bucket.site_bucket.id
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.cdn.id
}

output "cloudfront_domain_url" {
  value = "https://${aws_cloudfront_distribution.cdn.domain_name}"
}