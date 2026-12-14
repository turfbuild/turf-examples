terraform {
  # terraform.applying, below: Terraform 1.10 and OpenTofu 1.11.
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.17"
    }
  }
}

# With no role named, the provider finds credentials the usual way: a profile,
# or the environment. With the two roles named, it stores no key: it trades the
# engine's identity token for a role, one that only reads while it plans and one
# that writes while it applies. identity/ makes both (README, "Sign in with an
# identity token").
provider "aws" {
  region = var.aws_region

  dynamic "assume_role_with_web_identity" {
    for_each = var.plan_role_arn == null ? [] : [1]
    content {
      role_arn           = terraform.applying ? var.apply_role_arn : var.plan_role_arn
      web_identity_token = var.aws_identity_token
    }
  }
}
