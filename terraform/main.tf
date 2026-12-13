locals {
  env         = terraform.workspace
  name_prefix = "${var.project_name}-${local.env}"
}

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# 1. Private S3 Bucket for Static Assets (in ap-south-1 Mumbai for low-latency origin)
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

# Enable S3 Bucket Request Metrics so CloudWatch 5xxErrorRate works cleanly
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

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

# 2. CloudFront Origin Access Control (Zero-Trust S3 Access)
resource "aws_cloudfront_origin_access_control" "oac" {
  name                              = "${local.name_prefix}-oac"
  description                       = "OAC for ${local.name_prefix}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# 3. DevSecOps: Security Response Headers Policy
resource "aws_cloudfront_response_headers_policy" "security_headers" {
  name    = "${local.name_prefix}-security-headers"
  comment = "Enforce HSTS, X-Frame-Options, and Content-Type-Options"

  security_headers_config {
    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      preload                    = true
      override                   = true
    }
    content_type_options {
      override = true
    }
    frame_options {
      frame_option = "DENY"
      override     = true
    }
    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }
  }
}

# 4. CloudFront Distribution
resource "aws_cloudfront_distribution" "cdn" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  comment             = "CloudPulse Edge CDN (${upper(local.env)})"
  price_class         = "PriceClass_200"

  origin {
    domain_name              = aws_s3_bucket.site_bucket.bucket_regional_domain_name
    origin_id                = "S3-${aws_s3_bucket.site_bucket.id}"
    origin_access_control_id = aws_cloudfront_origin_access_control.oac.id
  }

  default_cache_behavior {
    allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cached_methods             = ["GET", "HEAD"]
    target_origin_id           = "S3-${aws_s3_bucket.site_bucket.id}"
    viewer_protocol_policy     = "redirect-to-https"
    compress                   = true
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security_headers.id

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    min_ttl     = 0
    default_ttl = local.env == "prod" ? 3600 : 60
    max_ttl     = local.env == "prod" ? 86400 : 300
  }

  # Custom 404 Error Page for Reliability
  custom_error_response {
    error_code            = 404
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 60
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

# 5. Bucket Policy Allowing ONLY This CloudFront Distribution
data "aws_iam_policy_document" "allow_cloudfront" {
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
      values   = [aws_cloudfront_distribution.cdn.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "site_policy" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id
  policy   = data.aws_iam_policy_document.allow_cloudfront.json
}

# 6. Monitoring & Reliability: CloudWatch Alarm in ap-south-1 (matches SNS region)
resource "aws_cloudwatch_metric_alarm" "cf_5xx_alarm" {
  provider            = aws.mumbai
  alarm_name          = "${local.name_prefix}-origin-health-alarm"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "5xxErrorRate"
  namespace           = "AWS/S3"
  period              = 300
  statistic           = "Average"
  threshold           = 5.0
  alarm_description   = "Triggers if S3 origin 5xx error rate exceeds 5% in ${local.env}"
  treat_missing_data  = "notBreaching"

  dimensions = {
    BucketName = aws_s3_bucket.site_bucket.id
    FilterId   = aws_s3_bucket_metric.site_metrics.name
  }

  alarm_actions = [var.sns_topic_arn]
}