# terraform-aws-eks-platform
# Author: Ayomide Olaniran Timothy (@Ayomide9ja)
#
# Root module wiring three small, single-purpose child modules:
#   modules/vpc  - VPC, public/private subnets, NAT, route tables
#   modules/eks  - EKS control plane, managed node group, core add-ons, OIDC
#   modules/irsa - IAM Roles for Service Accounts (least-privilege pod identity)

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

locals {
  name         = "${var.project_name}-${var.environment}"
  cluster_name = local.name

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    },
    var.tags,
  )
}

module "vpc" {
  source = "./modules/vpc"

  name               = local.name
  cidr_block         = var.vpc_cidr
  az_count           = var.az_count
  single_nat_gateway = var.single_nat_gateway
  cluster_name       = local.cluster_name
  tags               = local.common_tags
}

module "eks" {
  source = "./modules/eks"

  cluster_name                 = local.cluster_name
  cluster_version              = var.cluster_version
  private_subnet_ids           = module.vpc.private_subnet_ids
  endpoint_public_access       = var.endpoint_public_access
  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs
  node_instance_types          = var.node_instance_types
  node_desired_size            = var.node_desired_size
  node_min_size                = var.node_min_size
  node_max_size                = var.node_max_size
  tags                         = local.common_tags
}

# Example IRSA role: an application service account that may read one
# prefix of one S3 bucket. Copy this block per workload and scope the
# policy to exactly what that workload needs — no node-wide permissions.
module "irsa_app_s3_reader" {
  source = "./modules/irsa"

  role_name            = "${local.name}-app-s3-reader"
  oidc_provider_arn    = module.eks.oidc_provider_arn
  oidc_provider_url    = module.eks.oidc_provider_url
  namespace            = "app"
  service_account_name = "s3-reader"
  inline_policy_json   = data.aws_iam_policy_document.app_s3_reader.json
  tags                 = local.common_tags
}

data "aws_iam_policy_document" "app_s3_reader" {
  statement {
    sid       = "ListAppPrefix"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.name}-app-data"]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["app/*"]
    }
  }

  statement {
    sid       = "ReadAppObjects"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${local.name}-app-data/app/*"]
  }
}
