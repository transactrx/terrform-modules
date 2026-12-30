# An opt-in supplement to the existing GitHub deployment role. This does
# not change its trust policy or grant the runtime permission to launch EC2.
variable "enable_rscoder_ec2" {
  description = "Allow the RSCoder workflow to provision EC2 workspace profiles."
  type        = bool
  default     = false
  nullable    = false
}

variable "rscoder_environments" {
  description = "RSCoder deployment environments included when EC2 support is enabled."
  type        = set(string)
  default     = ["Development", "Production"]
  nullable    = false
  validation {
    condition     = length(var.rscoder_environments) > 0 && alltrue([for env in var.rscoder_environments : env == "Development" || env == "Production"])
    error_message = "Choose Development, Production, or both."
  }
}

locals {
  rscoder_ec2_iam = "arn:aws:iam::${data.aws_caller_identity.current.account_id}"
  # Check the GitHub OIDC subject as well as the caller-selected session
  # name. Keep each environment's resources and credentials paired.
  rscoder_ec2_conditions = {
    for env in var.rscoder_environments : env => {
      StringEquals = {
        "aws:userid" = "${aws_iam_role.github_actions.unique_id}:rscoder-${lower(env)}-ec2-deploy"
        "token.actions.githubusercontent.com:sub" = [
          "repo:transactrx/RSCoder:environment:${env}",
          "repo:transactrx@3543463/RSCoder@1494305582:environment:${env}"
        ]
      }
    }
  }
}

resource "aws_iam_role_policy" "rscoder_ec2_profile" {
  count = var.enable_rscoder_ec2 && (var.region == "" || var.region == "east") ? 1 : 0

  name = "allow_rscoder_ec2_profile"
  role = aws_iam_role.github_actions.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = flatten([
      for env, condition in local.rscoder_ec2_conditions : [
        {
          Effect = "Allow"
          Action = [
            "iam:GetInstanceProfile", "iam:CreateInstanceProfile", "iam:AddRoleToInstanceProfile",
            "iam:TagInstanceProfile", "iam:ListInstanceProfileTags"
          ]
          Resource  = "${local.rscoder_ec2_iam}:instance-profile/rscoder-${lower(env)}-ec2-host"
          Condition = condition
        },
        {
          Effect    = "Allow"
          Action    = "iam:TagRole"
          Resource  = [for role in ["host", "agent"] : "${local.rscoder_ec2_iam}:role/rscoder-${lower(env)}-ec2-${role}"]
          Condition = condition
        }
      ]
    ])
  })
}
