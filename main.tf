data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  issuer_host = "app.distroproof.com/oidc"
  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  ec2_arn     = "arn:${local.partition}:ec2:*:${local.account_id}"

  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.distroproof[0].arn : "arn:${local.partition}:iam::${local.account_id}:oidc-provider/${local.issuer_host}"

  # Publishers of the official distribution images (commercial AWS regions).
  official_image_owners = [
    "amazon",       # Amazon Linux
    "099720109477", # Canonical (Ubuntu)
    "136693071363", # Debian
    "125523088429", # Fedora and CentOS Stream
    "764336703387", # AlmaLinux
    "792107900819", # Rocky Linux
    "013907871322", # SUSE (SLES)
    "309956199498", # Red Hat (RHEL)
  ]
  image_owners = concat(local.official_image_owners, [local.account_id])

  tags = merge(var.tags, { "distroproof:managed" = "true" })
}

# AWS trusts app.distroproof.com through its own library of root CAs, so no
# thumbprint is needed (thumbprint_list is optional since AWS provider 5.81).
resource "aws_iam_openid_connect_provider" "distroproof" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://${local.issuer_host}"
  client_id_list = ["sts.amazonaws.com"]
  tags           = local.tags
}

data "aws_iam_policy_document" "trust" {
  statement {
    sid     = "DistroproofTeamOnly"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:sub"
      values   = [var.distroproof_subject]
    }
  }
}

data "aws_iam_policy_document" "permissions" {
  # New instances only with the Distroproof tag, an allowed type and IMDSv2.
  statement {
    sid       = "LaunchTaggedInstances"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["${local.ec2_arn}:instance/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/distroproof:managed"
      values   = ["true"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
    condition {
      test     = "StringEquals"
      variable = "ec2:InstanceType"
      values   = var.allowed_instance_types
    }
    condition {
      test     = "StringEquals"
      variable = "ec2:MetadataHttpTokens"
      values   = ["required"]
    }
  }

  # Root volumes created by the launch carry the same tag.
  statement {
    sid       = "LaunchTaggedVolumes"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["${local.ec2_arn}:volume/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/distroproof:managed"
      values   = ["true"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }

  # Existing network pieces a launch refers to (default VPC unless set in Distroproof).
  statement {
    sid     = "LaunchIntoNetwork"
    effect  = "Allow"
    actions = ["ec2:RunInstances"]
    resources = [
      "${local.ec2_arn}:subnet/*",
      "${local.ec2_arn}:security-group/*",
      "${local.ec2_arn}:network-interface/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }

  statement {
    sid       = "LaunchFromImages"
    effect    = "Allow"
    actions   = ["ec2:RunInstances"]
    resources = ["arn:${local.partition}:ec2:*::image/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }

    dynamic "condition" {
      for_each = var.restrict_image_owners ? [1] : []
      content {
        test     = "StringEquals"
        variable = "ec2:Owner"
        values   = local.image_owners
      }
    }
  }

  # Tags can be set only as part of the launch, never on existing resources.
  statement {
    sid     = "TagOnlyAtLaunch"
    effect  = "Allow"
    actions = ["ec2:CreateTags"]
    resources = [
      "${local.ec2_arn}:instance/*",
      "${local.ec2_arn}:volume/*",
      "${local.ec2_arn}:network-interface/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["RunInstances"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }

  statement {
    sid       = "ManageOnlyTaggedInstances"
    effect    = "Allow"
    actions   = ["ec2:TerminateInstances", "ec2:GetConsoleOutput"]
    resources = ["${local.ec2_arn}:instance/*"]

    condition {
      test     = "StringEquals"
      variable = "ec2:ResourceTag/distroproof:managed"
      values   = ["true"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }

  # Describe calls do not support resource-level permissions.
  statement {
    sid    = "ReadOnlyLookups"
    effect = "Allow"
    actions = [
      "ec2:DescribeInstances",
      "ec2:DescribeImages",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeInstanceTypeOfferings",
      "ec2:DescribeSubnets",
      "ec2:DescribeVpcs",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeRegions",
      "ec2:DescribeAvailabilityZones",
    ]
    resources = ["*"] #trivy:ignore:AVD-AWS-0057 Describe actions only support "*"

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }

  # Public parameters with the latest official image IDs.
  statement {
    sid       = "PublicImageParameters"
    effect    = "Allow"
    actions   = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = ["arn:${local.partition}:ssm:*::parameter/aws/service/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }
}

resource "aws_iam_role" "distroproof" {
  name                 = var.role_name
  description          = "Assumed by Distroproof through OIDC to launch and terminate tagged EC2 test VMs."
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 3600
  tags                 = local.tags
}

resource "aws_iam_role_policy" "distroproof" {
  name   = "DistroproofTestRunner"
  role   = aws_iam_role.distroproof.id
  policy = data.aws_iam_policy_document.permissions.json
}
