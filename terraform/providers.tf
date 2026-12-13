terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "CloudPulse"
      Environment = terraform.workspace
      ManagedBy   = "Terraform"
    }
  }
}

provider "aws" {
  alias  = "mumbai"
  region = "ap-south-1"

  default_tags {
    tags = {
      Project     = "CloudPulse"
      Environment = terraform.workspace
      ManagedBy   = "Terraform"
    }
  }
}