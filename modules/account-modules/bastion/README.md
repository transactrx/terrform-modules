# bastion

A bastion host that is always a fresh, fully updated Amazon Linux 2023 instance. Nobody patches it, and nothing on it gets old, so it doesn't pile up Inspector findings.

## Two modes

**On demand (default).** Nothing runs until someone needs the bastion:
- Start it with the `start_command` output (`aws autoscaling set-desired-capacity --auto-scaling-group-name <name> --desired-capacity 1`). A new instance from the newest image is reachable through Session Manager in about a minute, and finishes installing updates shortly after.
- It stops itself every evening (`auto_stop_schedule`, default 19:00 America/New_York), or stop it sooner with `stop_command`. Stopping terminates the instance; the next start is a new one.
- While it's off there is no instance, no cost, and nothing for Inspector to report.

**Always on** (`always_on = true`). One instance runs all the time and is replaced with a fresh one every week (`replacement_schedule`, default Sundays 06:00 America/New_York). Each replacement launches the new instance before terminating the old one.

In both modes:
- The launch template's AMI is `resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`, resolved at every launch. At boot the instance installs every update from the latest Amazon Linux 2023 repository (fixes can reach the repository before AWS ships them in an AMI), runs your `user_data`, and reboots once if it installed a new kernel.
- `max_instance_lifetime_days` (default 8) replaces any instance older than that, as a backstop.
- The security group has no inbound rules. Access is through SSM Session Manager only: no SSH key, and no public IP even in a public subnet. IMDSv2 is required and the root volume is encrypted.

## Usage

```hcl
module "bastion_role" {
  source = "git::https://github.com/transactrx/terrform-modules.git//modules/account-modules/bastion_role?ref=master"
  name   = "${local.config.name}-bastion-role"
}

module "bastion" {
  source                = "git::https://github.com/transactrx/terrform-modules.git//modules/account-modules/bastion?ref=master"
  name                  = "${local.config.name}-bastion"
  vpc_id                = module.vpc.vpcId
  subnet_ids            = module.vpc.privateSubnetIds
  instance_profile_name = module.bastion_role.instance_profile
}
```

The subnets need outbound access to SSM and the Amazon Linux repositories (NAT gateway or transit gateway). Starting and stopping is done outside Terraform; an apply never starts or stops an on-demand bastion.

## Connecting

The instance ID changes every time a new instance launches, and during an always-on replacement two instances run for about five minutes. Use the newest running instance in the group:

```bash
aws ec2 describe-instances --filters Name=tag:aws:autoscaling:groupName,Values=<name> Name=instance-state-name,Values=running --query 'sort_by(Reservations[].Instances[], &LaunchTime)[-1].InstanceId' --output text
```

Then, for example, forward a database port:

```bash
aws ssm start-session --target <instance-id> --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=<db-host>,portNumber=5432,localPortNumber=5432
```

In IAM policies, scope Session Manager access with `ssm:resourceTag/aws:autoscaling:groupName`, not instance IDs.

## What to expect

- **Auto-stop and replacements end open sessions and port forwards.** Pick schedules when nobody is connected. Changing the launch template (instance type, `user_data`, `tags`, AMI parameter) also replaces a running bastion right away.
- **Nothing on the instance survives.** Install tools through `user_data`, which runs at every launch. Keep keys and data off the instance.
- **The private IP changes.** Allow the bastion on targets by its security group (`security_group_id` output, or pass existing groups in `additional_security_group_ids`). That works within the VPC and wherever security-group references work. Targets reached over cross-region peering, Azure or on-premises need the subnet CIDRs instead.
- **If a running bastion is unreachable** (for example, a stuck SSM agent), replace it: `aws autoscaling start-instance-refresh --auto-scaling-group-name <name>`.
- **First Auto Scaling group in an account:** AWS creates its service-linked role during the first apply, and the first launch can fail with "Authentication Failure" while that role propagates. Run `terraform apply` again.
- **Renaming** (`name`) recreates everything.
- Use the `arm64` AMI parameter only with a Graviton instance type (t4g, m7g, ...). The module checks this.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 5.40 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 5.40 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_autoscaling_group.bastion](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_group) | resource |
| [aws_autoscaling_schedule.auto_stop](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_schedule) | resource |
| [aws_iam_role.scheduler](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.scheduler](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_launch_template.bastion](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/launch_template) | resource |
| [aws_scheduler_schedule.replace](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/scheduler_schedule) | resource |
| [aws_security_group.bastion](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_additional_security_group_ids"></a> [additional\_security\_group\_ids](#input\_additional\_security\_group\_ids) | Extra security groups to attach, e.g. ones that databases already allow. | `list(string)` | `[]` | no |
| <a name="input_always_on"></a> [always\_on](#input\_always\_on) | false (default): no instance runs until someone starts one (see the start\_command output), and auto\_stop\_schedule stops it. true: one instance always runs and is replaced on replacement\_schedule. | `bool` | `false` | no |
| <a name="input_ami_ssm_parameter"></a> [ami\_ssm\_parameter](#input\_ami\_ssm\_parameter) | Public SSM parameter that names the Amazon Linux 2023 AMI. It is resolved at every launch. Use the arm64 parameter only with a Graviton instance type (t4g, m7g, ...). | `string` | `"/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"` | no |
| <a name="input_auto_stop_schedule"></a> [auto\_stop\_schedule](#input\_auto\_stop\_schedule) | On demand only: when a running bastion is stopped, as a Unix cron expression (minute hour day month weekday) in schedule\_timezone. Default 19:00 every day. null never stops it automatically. | `string` | `"0 19 * * *"` | no |
| <a name="input_instance_profile_name"></a> [instance\_profile\_name](#input\_instance\_profile\_name) | Instance profile with AmazonSSMManagedInstanceCore, e.g. module.bastion\_role.instance\_profile. | `string` | n/a | yes |
| <a name="input_instance_type"></a> [instance\_type](#input\_instance\_type) | EC2 instance type. Use t3.micro or larger; dnf runs out of memory on nano types. | `string` | `"t3.micro"` | no |
| <a name="input_max_instance_lifetime_days"></a> [max\_instance\_lifetime\_days](#input\_max\_instance\_lifetime\_days) | Backstop: AWS replaces any instance older than this many days (1-365), e.g. a missed weekly replacement or an on-demand bastion with auto-stop turned off. | `number` | `8` | no |
| <a name="input_name"></a> [name](#input\_name) | Bastion name, used for the Name tag, Auto Scaling group, launch template and security group. | `string` | n/a | yes |
| <a name="input_replacement_schedule"></a> [replacement\_schedule](#input\_replacement\_schedule) | Always on only: when the bastion is replaced with a fresh instance, as an EventBridge Scheduler cron expression in schedule\_timezone. Pick a time nobody is connected; replacement ends open sessions. | `string` | `"cron(0 6 ? * SUN *)"` | no |
| <a name="input_root_volume_size"></a> [root\_volume\_size](#input\_root\_volume\_size) | Root volume size in GiB. | `number` | `8` | no |
| <a name="input_schedule_timezone"></a> [schedule\_timezone](#input\_schedule\_timezone) | Time zone for auto\_stop\_schedule and replacement\_schedule. | `string` | `"America/New_York"` | no |
| <a name="input_subnet_ids"></a> [subnet\_ids](#input\_subnet\_ids) | Private subnets to launch in. They need outbound access to SSM and the Amazon Linux repositories (NAT or transit gateway). | `list(string)` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Extra tags for the instance, its volume and the module's resources. | `map(string)` | `{}` | no |
| <a name="input_user_data"></a> [user\_data](#input\_user\_data) | Optional shell script (bash, no #! line needed) run at every launch after the OS update, to install tools the bastion needs. Anything else on the instance is lost at each replacement. | `string` | `null` | no |
| <a name="input_vpc_id"></a> [vpc\_id](#input\_vpc\_id) | VPC the bastion runs in. | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_autoscaling_group_name"></a> [autoscaling\_group\_name](#output\_autoscaling\_group\_name) | Auto Scaling group that keeps the bastion running. The instance ID changes at every replacement; look it up by this group (see README). |
| <a name="output_launch_template_id"></a> [launch\_template\_id](#output\_launch\_template\_id) | Launch template used by the Auto Scaling group. |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | The bastion's security group. Allow it on targets in the same VPC or reachable by security-group reference; the private IP changes at every replacement. Its egress is managed inline, so don't attach separate egress rule resources to it. |
| <a name="output_start_command"></a> [start\_command](#output\_start\_command) | Starts the bastion (on demand). The instance is ready for Session Manager in about two minutes. |
| <a name="output_stop_command"></a> [stop\_command](#output\_stop\_command) | Stops (terminates) the bastion when on demand. |
<!-- END_TF_DOCS -->
