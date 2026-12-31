terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}


variable "account" {
  description = "Expected hosting AWS account ID."
  type        = string
}
variable "backend" {
  description = "The single RSCoder backend trusted by this instance."
  type        = string
  validation {
    condition     = contains(["Development", "Production"], var.backend)
    error_message = "Choose Development or Production."
  }
}
variable "networks" {
  description = "Workspace VPCs and their private application subnets, keyed by name."
  type        = map(object({ id = string, subnets = set(string) }))
  validation {
    condition     = length(var.networks) > 0 && alltrue([for n in var.networks : length(n.subnets) > 0 && length(n.subnets) <= 16])
    error_message = "Provide one to sixteen private subnets for each VPC."
  }
}

data "aws_caller_identity" "current" {
  lifecycle {
    postcondition {
      condition     = self.account_id == var.account && data.aws_region.current.name == "us-east-1"
      error_message = "Check the expected RSCoder hosting account and us-east-1 provider."
    }
  }
}
data "aws_region" "current" {}

locals {
  backend_id = { Development = "386128822572", Production = "578577428029" }[var.backend]
  prefix     = "rscoder-${lower(var.backend)}"
  name       = "${local.prefix}-hosting-ec2"
  sleep      = "arn:aws:s3:::${local.prefix}-sleep-${local.backend_id}"
  delegation = "arn:aws:s3:::${local.prefix}-delegation-${local.backend_id}"
  queue      = "arn:aws:sqs:us-east-1:${local.backend_id}:${local.prefix}"
  trust = { for principal in ["orchestrator", "broker"] : principal => jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow", Action = "sts:AssumeRole"
      Principal = { AWS = "arn:aws:iam::${local.backend_id}:root" }
      Condition = { ArnEquals = { "aws:PrincipalArn" = "arn:aws:iam::${local.backend_id}:role/${local.prefix}-${principal}" } }
    }]
  }) }
  base    = "arn:aws:ec2:us-east-1:${data.aws_caller_identity.current.account_id}"
  tags    = { Project = "RSCoder", Environment = var.backend, "rscoder:managed" = "true" }
  managed = { for k, v in local.tags : "aws:ResourceTag/${k}" => v }
  # Ordinary AMI tags are private to the owner. Only a shared, owner-set tag
  # can identify the template to an enrolled member's dispatch role.
  image_tags = var.account == local.backend_id ? merge(local.managed, { "aws:ResourceTag/rscoder:purpose" = "workspace-ami" }) : {
    "aws:ResourceTag/ec2:SharedTag/RSCoder" = "${local.prefix}-ami"
  }
  creation  = { for k, v in local.tags : "aws:RequestTag/${k}" => v }
  resources = [for r in ["network-interface", "volume", "instance"] : "${local.base}:${r}/*"]
}

resource "aws_iam_role" "dispatch" {
  name               = "${local.name}-dispatch"
  assume_role_policy = local.trust.orchestrator
  tags               = local.tags
}
resource "aws_iam_role" "inspect" {
  name               = "${local.name}-inspect"
  assume_role_policy = local.trust.broker
  tags               = local.tags
}

# The instance profile carries only Session Manager permissions.
resource "aws_iam_role" "host" {
  name = "${local.name}-host"
  tags = local.tags
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}

resource "aws_iam_instance_profile" "host" {
  name = aws_iam_role.host.name
  role = aws_iam_role.host.name
  tags = local.tags
}

resource "aws_iam_role_policy" "host" {
  name = "session-manager-and-workspace-image"
  role = aws_iam_role.host.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ssm:UpdateInstanceInformation", "ssmmessages:CreateControlChannel",
        "ssmmessages:OpenControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenDataChannel"],
        Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } }
      }
    ]
  })
}

# Only the central worker issues the short-lived guest role, named for the
# exact instance generation. The host cannot choose or mint that identity.
resource "aws_iam_role" "agent" {
  name               = "${local.name}-agent"
  tags               = local.tags
  assume_role_policy = local.trust.orchestrator
}

resource "aws_iam_role_policy" "agent" {
  name = "bedrock-and-private-session"
  role = aws_iam_role.agent.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DiscoverBedrockModels"
        Effect    = "Allow"
        Action    = ["bedrock:ListInferenceProfiles", "bedrock:ListFoundationModels", "bedrock:GetFoundationModelAvailability"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } }
      },
      # Bedrock Runtime authorizes Responses API calls against the project
      # as well as the inference targets allowed below.
      {
        Effect   = "Allow"
        Action   = "bedrock:InvokeModel"
        Resource = "arn:aws:bedrock:us-east-1:${var.account}:project/default"
      },
      {
        # A profile requires access to each foundation model it can route to,
        # including destinations outside the region where the request starts.
        Effect = "Allow"
        Action = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
        Resource = [
          "arn:aws:bedrock:*:${var.account}:inference-profile/*",
          "arn:aws:bedrock:*::foundation-model/*",
        ]
      },
      {
        Effect = "Allow"
        Action = "s3:PutObject"
        Resource = [
          "${local.sleep}/saved/$${aws:userid}",
          "${local.sleep}/activity/$${aws:userid}",
        ]
      },
      {
        Effect    = "Allow"
        Action    = "s3:ListBucket"
        Resource  = local.sleep
        Condition = { StringEquals = { "s3:prefix" = "exchange/$${aws:userid}/" } }
      },
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${local.sleep}/exchange/$${aws:userid}/*"
      },
      {
        Effect   = "Allow"
        Action   = "s3:PutObject"
        Resource = "${local.sleep}/exchange/$${aws:userid}/downloads/*"
      },
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${local.sleep}/profiles/$${aws:userid}"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:DeleteObject"]
        Resource = "${local.sleep}/inbox/$${aws:userid}/*"
      },
      {
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = ["${local.queue}-delegation", "${local.queue}-turns"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:DeleteObject"]
        Resource = "${local.delegation}/results/$${aws:userid}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "inspect" {
  name = "inspect-ec2-workspaces"
  role = aws_iam_role.inspect.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow", Action = "ec2:DescribeInstances", Resource = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } }
    }]
  })
}

# Limit image key use to EBS and the publisher's regional AMI alias.
resource "aws_iam_role_policy" "shared_image" {
  name = "launch-shared-ec2-image"
  role = aws_iam_role.dispatch.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow", Resource = "arn:aws:kms:us-east-1:${local.backend_id}:key/*"
        Action    = ["kms:Decrypt", "kms:DescribeKey", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKeyWithoutPlaintext"]
        Condition = { "ForAnyValue:StringEquals" = { "kms:ResourceAliases" = "alias/${local.prefix}-ami" }, StringEquals = { "kms:ViaService" = "ec2.us-east-1.amazonaws.com" } }
      },
      {
        Effect = "Allow", Resource = "arn:aws:kms:us-east-1:${local.backend_id}:key/*", Action = "kms:CreateGrant"
        Condition = {
          "ForAnyValue:StringEquals" = { "kms:ResourceAliases" = "alias/${local.prefix}-ami" }, StringEquals = { "kms:ViaService" = "ec2.us-east-1.amazonaws.com" }
          Bool                       = { "kms:GrantIsForAWSResource" = "true" }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "dispatch" {
  name = "manage-ec2-workspaces"
  role = aws_iam_role.dispatch.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "ssm:GetParameter", Resource = aws_ssm_parameter.hosting.arn },
      {
        Effect   = "Allow"
        Action   = ["ec2:DescribeInstances", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeInstanceTypeOfferings"]
        Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } }
      },
      {
        Effect    = "Allow", Action = "iam:PassRole", Resource = aws_iam_role.host.arn
        Condition = { StringEquals = { "iam:PassedToService" = "ec2.amazonaws.com" } }
      },
      {
        # EC2 image ARNs omit the account. Check the trusted publisher too.
        Effect = "Allow", Action = "ec2:RunInstances", Resource = "arn:aws:ec2:us-east-1::image/ami-*"
        Condition = {
          StringEquals = merge(local.image_tags, { "ec2:Owner" = local.backend_id })
          Bool         = { "ec2:Public" = "false" }
        }
      },
      {
        Effect = "Allow", Action = "ec2:RunInstances"
        Resource = concat(
          [for v in aws_security_group.workspace : "${local.base}:security-group/${v.id}"],
          [for id in flatten([for v in var.networks : sort(tolist(v.subnets))]) : "${local.base}:subnet/${id}"]
        )
      },
      {
        Effect = "Allow", Action = "ec2:RunInstances", Resource = "${local.base}:instance/*"
        Condition = {
          StringEquals = merge(local.creation, { "ec2:InstanceType" = "t9g.medium", "ec2:MetadataHttpTokens" = "required" })
          ArnEquals    = { "ec2:InstanceProfile" = aws_iam_instance_profile.host.arn }
        }
      },
      {
        Effect    = "Allow", Action = "ec2:RunInstances", Resource = "${local.base}:volume/*"
        Condition = { Bool = { "ec2:Encrypted" = "true" } }
      },
      {
        Effect    = "Allow", Action = "ec2:RunInstances", Resource = "${local.base}:network-interface/*"
        Condition = { Bool = { "ec2:AssociatePublicIpAddress" = "false" } }
      },
      # Reject a missing flag even in subnets with public IPv4 enabled by default.
      {
        Effect    = "Deny", Action = "ec2:RunInstances", Resource = "arn:aws:ec2:*:*:network-interface/*"
        Condition = { BoolIfExists = { "ec2:AssociatePublicIpAddress" = "true" } }
      },
      {
        Effect = "Deny"
        Action = ["ec2:AssociateAddress", "ec2:AssignIpv6Addresses", "ec2:AttachNetworkInterface",
        "ec2:ModifyInstanceAttribute", "ec2:ModifyNetworkInterfaceAttribute", "ec2:ModifySubnetAttribute"]
        Resource = "*"
      },
      {
        Effect    = "Allow", Action = "ec2:CreateTags", Resource = local.resources
        Condition = { StringEquals = merge(local.creation, { "ec2:CreateAction" = "RunInstances" }) }
      },
      {
        Effect    = "Allow", Action = ["ec2:StopInstances", "ec2:StartInstances", "ec2:TerminateInstances"]
        Resource  = "${local.base}:instance/*"
        Condition = { StringEquals = local.managed, ArnEquals = { "ec2:InstanceProfile" = aws_iam_instance_profile.host.arn } }
      },
      {
        Effect    = "Allow", Action = "ssm:StartSession", Resource = "${local.base}:instance/*"
        Condition = { StringEquals = local.managed }
      },
      { Effect = "Allow", Action = "ssm:StartSession", Resource = "arn:aws:ssm:us-east-1::document/AWS-StartPortForwardingSession" },
      # End a control session even if the plugin never opened its socket.
      # Session Manager assigns these tags from the authenticated request.
      {
        Effect   = "Allow", Action = "ssm:TerminateSession"
        Resource = "arn:aws:ssm:us-east-1:${var.account}:session/*"
        Condition = {
          StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" }
          StringLike   = { "ssm:resourceTag/aws:ssmmessages:target-id" = "i-*" }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "usage" {
  name = "send-ec2-token-counters"
  role = aws_iam_role.agent.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sqs:SendMessage"
      Resource = "arn:aws:sqs:us-east-1:${local.backend_id}:${local.prefix}-usage"
    }]
  })
}
