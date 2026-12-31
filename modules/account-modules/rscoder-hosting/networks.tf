locals {
  agent_egress = [
    { protocol = "tcp", first = 22, last = 22, cidr = "0.0.0.0/0" },
    { protocol = "tcp", first = 443, last = 443, cidr = "0.0.0.0/0" },
    { protocol = "tcp", first = 0, last = 65535, cidr = "10.0.0.0/8" },
    { protocol = "udp", first = 0, last = 65535, cidr = "10.0.0.0/8" },
  ]

}

data "aws_subnets" "workspace" {
  for_each = var.networks
  filter {
    name   = "vpc-id"
    values = [each.value.id]
  }
  filter {
    name   = "subnet-id"
    values = each.value.subnets
  }
  filter {
    name   = "map-public-ip-on-launch"
    values = ["false"]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}

resource "aws_security_group" "workspace" {
  for_each    = var.networks
  name        = "${local.name}-${each.value.id}"
  description = "Outbound HTTPS and SSH/SFTP for RSCoder agent tasks"
  vpc_id      = each.value.id
  tags        = local.tags
  ingress     = []
  dynamic "egress" {
    for_each = local.agent_egress
    content {
      protocol    = egress.value.protocol
      from_port   = egress.value.first
      to_port     = egress.value.last
      cidr_blocks = [egress.value.cidr]
    }
  }
  lifecycle {
    precondition {
      condition = (
        toset(data.aws_subnets.workspace[each.key].ids) == toset(each.value.subnets)
      )
      error_message = "Verify the VPC, subnet state, and public IPv4 auto-assignment."
    }
  }
}

# Discovery metadata only. Enabling new launches is a backend Admin decision.
resource "aws_ssm_parameter" "hosting" {
  name = "/rscoder/${lower(var.backend)}/hosting"
  type = "String"
  tags = local.tags
  value = jsonencode({
    version         = 1
    account         = data.aws_caller_identity.current.account_id
    backend         = var.backend
    backend_account = local.backend_id
    dispatch        = aws_iam_role.dispatch.arn
    inspect         = aws_iam_role.inspect.arn
    profile         = aws_iam_instance_profile.host.arn
    agent           = aws_iam_role.agent.arn
    agent_id        = aws_iam_role.agent.unique_id
    networks = [for name, net in var.networks : {
      name = name, id = net.id, group = aws_security_group.workspace[name].id, subnets = sort(tolist(net.subnets))
    }]
  })
}
