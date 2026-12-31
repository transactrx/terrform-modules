# RSCoder EC2 hosting

Instantiate once per trusted backend in the account's us-east-1 network root.
For overlap, use a separate for_each key for each backend. Each has its own
roles, instance profile, security groups and discovery parameter. Supply
the expected account ID and the VPC module's private application subnets.

The dispatch and agent roles trust the corresponding orchestrator. Only the
broker may assume the inspection role. The EC2 profile provides Session
Manager transport. The backend must separately authorize role assumption,
image access and the agent's access to its central queues and buckets.

The worker can read /rscoder/<lowercase backend>/hosting through dispatch.
Treat the parameter as discovery data and validate account, role ARNs and
network identifiers against AWS. This module never launches an instance or
grants application membership. Turn off new launches in Admin before retiring
infrastructure. Drain or migrate existing workspaces first.

Run terraform test with the existing AWS provider to check both trusts,
network membership and wrong-account rejection using mock data.

<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_iam_instance_profile.host](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_role.agent](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.dispatch](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.host](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.inspect](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.agent](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.dispatch](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.host](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.inspect](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.shared_image](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.usage](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_security_group.workspace](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_ssm_parameter.hosting](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |
| [aws_subnets.workspace](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/subnets) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_account"></a> [account](#input\_account) | Expected hosting AWS account ID. | `string` | n/a | yes |
| <a name="input_backend"></a> [backend](#input\_backend) | The single RSCoder backend trusted by this instance. | `string` | n/a | yes |
| <a name="input_networks"></a> [networks](#input\_networks) | Workspace VPCs and their private application subnets, keyed by name. | `map(object({ id = string, subnets = set(string) }))` | n/a | yes |

## Outputs

No outputs.
<!-- END_TF_DOCS -->