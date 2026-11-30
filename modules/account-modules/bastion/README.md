# bastion

A bastion host that is replaced with a fresh instance every week, so nothing on it gets old and nobody patches it. Inspector findings close when each old instance is terminated.

It creates:
- An Auto Scaling group of one instance. Each replacement launches the new instance before terminating the old one, so a bastion is always available.
- A launch template whose AMI is `resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`, resolved at every launch. At boot the instance installs every update from the latest Amazon Linux 2023 repository (fixes can reach the repository before AWS ships them in an AMI), runs your `user_data`, and reboots once if it installed a new kernel.
- An EventBridge schedule that replaces the bastion at a fixed time (default Sundays 06:00 America/New_York). `max_instance_lifetime_days` (default 8) is a backstop if a scheduled replacement is missed.
- A security group with no inbound rules. Access is through SSM Session Manager only: no SSH key, and no public IP even in a public subnet. IMDSv2 is required and the root volume is encrypted.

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

The subnets need outbound access to SSM and the Amazon Linux repositories (NAT gateway or transit gateway).

## Connecting

The instance ID changes at every replacement, and two instances run for about five minutes during one. Use the newest running instance in the group:

```bash
aws ec2 describe-instances --filters Name=tag:aws:autoscaling:groupName,Values=<name> Name=instance-state-name,Values=running --query 'sort_by(Reservations[].Instances[], &LaunchTime)[-1].InstanceId' --output text
```

Then, for example, forward a database port:

```bash
aws ssm start-session --target <instance-id> --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=<db-host>,portNumber=5432,localPortNumber=5432
```

In IAM policies, scope Session Manager access with `ssm:resourceTag/aws:autoscaling:groupName`, not instance IDs.

## What to expect

- **Each replacement ends open sessions and port forwards.** Set `replacement_schedule` to a time nobody is connected. Changing the launch template (instance type, `user_data`, `tags`, AMI parameter) also replaces the bastion right away.
- **Nothing on the instance survives a replacement.** Install tools through `user_data`, which runs at every launch. Keep keys and data off the instance.
- **The private IP changes.** Allow the bastion on targets by its security group (`security_group_id` output, or pass existing groups in `additional_security_group_ids`). That works within the VPC and wherever security-group references work. Targets reached over cross-region peering, Azure or on-premises need the subnet CIDRs instead.
- **If the bastion is unreachable** (for example, a stuck SSM agent), replace it now: `aws autoscaling start-instance-refresh --auto-scaling-group-name <name>`.
- **First Auto Scaling group in an account:** AWS creates its service-linked role during the first apply, and the first launch can fail with "Authentication Failure" while that role propagates. Run `terraform apply` again.
- **Renaming** (`name`) recreates everything, with a few minutes without a bastion.
- Use the `arm64` AMI parameter only with a Graviton instance type (t4g, m7g, ...). The module checks this.

<!-- BEGIN_TF_DOCS -->
<!-- END_TF_DOCS -->
