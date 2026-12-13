variable "project_name" {
  description = "Base name for CloudPulse resources"
  type        = string
  default     = "cloudpulse-edge"
}

variable "sns_topic_arn" {
  description = "SNS Topic ARN created in Phase 1 for CloudWatch Alerts"
  type        = string
}