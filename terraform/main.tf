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
  block_public_policy     = false
  ignore_public_acls      = true
  restrict_public_buckets = false
}

resource "aws_s3_bucket_versioning" "site_versioning" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Static Website Configuration (with custom 404.html)
resource "aws_s3_bucket_website_configuration" "site_website" {
  provider = aws.mumbai
  bucket   = aws_s3_bucket.site_bucket.id

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "404.html"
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

# 2. Least-Privilege Read-Only Bucket Policy (Only s3:GetObject allowed)
data "aws_iam_policy_document" "public_read_only" {
  statement {
    sid    = "PublicReadGetObjectOnly"
    effect = "Allow"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.site_bucket.arn}/*"]
  }
}

resource "aws_s3_bucket_policy" "site_policy" {
  provider   = aws.mumbai
  bucket     = aws_s3_bucket.site_bucket.id
  policy     = data.aws_iam_policy_document.public_read_only.json
  depends_on = [aws_s3_bucket_public_access_block.site_pab]
}

# 3. Monitoring & Reliability: CloudWatch 5xx Alarm -> SNS Email Alert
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