locals {
  env         = terraform.workspace
  name_prefix = "${var.project_name}-${local.env}"
}

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# 1. S3 Bucket for Static Website Hosting (ap-south-1 Mumbai)
resource "aws_s3_bucket" "site_bucket" {
  provider      = aws.mumbai
  bucket        = "${local.name_prefix}-${random_id.bucket_suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "site_pab" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "site_versioning" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Enable S3 Request Metrics for CloudWatch 5xx Monitoring
resource "aws_s3_bucket_metric" "site_metrics" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id
  name     = "EntireBucket"
}

# Cost & Storage Hygiene: Clean up incomplete uploads and old versions
resource "aws_s3_bucket_lifecycle_configuration" "site_lifecycle" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id

  rule {
    id     = "hygiene-cleanup"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

# 2. CloudFront Origin Access Control (OAC) & Distribution (Plan A: Zero-Trust HTTPS)
resource "aws_cloudfront_origin_access_control" "site_oac" {
  name                              = "${local.name_prefix}-oac"
  description                       = "Origin Access Control for ${local.name_prefix} private S3 bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "site_cdn" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  comment             = "CloudPulse ${upper(local.env)} Edge Distribution"

  origin {
    domain_name              = aws_s3_bucket.site_bucket.bucket_regional_domain_name
    origin_id                = "S3-${aws_s3_bucket.site_bucket.id}"
    origin_access_control_id = aws_cloudfront_origin_access_control.site_oac.id
  }

  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "S3-${aws_s3_bucket.site_bucket.id}"
    viewer_protocol_policy = "redirect-to-https"
    compress               = true

    forwarded_values {
      query_string = false

      cookies {
        forward = "none"
      }
    }
  }

  custom_error_response {
    error_code         = 403
    response_code      = 404
    response_page_path = "/404.html"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 404
    response_page_path = "/404.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# 3. Zero-Trust Bucket Policy (Allow s3:GetObject strictly from this CloudFront distribution)
data "aws_iam_policy_document" "cloudfront_read_only" {
  statement {
    sid    = "AllowCloudFrontServicePrincipalReadOnly"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.site_bucket.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site_cdn.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "site_policy" {
  provider   = aws.mumbai
  bucket     = aws_s3_bucket.site_bucket.id
  policy     = data.aws_iam_policy_document.cloudfront_read_only.json
  depends_on = [aws_s3_bucket_public_access_block.site_pab]
}

# 4. Monitoring & Reliability: CloudWatch 5xx Alarm -> SNS Email Alert
resource "aws_cloudwatch_metric_alarm" "s3_5xx_alarm" {
  provider            = aws.mumbai
  alarm_name          = "${local.name_prefix}-origin-health-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "5xxErrors"
  namespace           = "AWS/S3"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "Triggers if S3 5xxErrors >= 1 within 5 minutes in ${local.env}"
  treat_missing_data  = "notBreaching"

  dimensions = {
    BucketName = aws_s3_bucket.site_bucket.id
    FilterId   = aws_s3_bucket_metric.site_metrics.name
  }

  alarm_actions = [var.sns_topic_arn]
}