locals {
  tags = merge(var.tags, { Name = var.name })

  # Every launch moves to the latest Amazon Linux 2023 repository (a new AMI
  # can lag fixes already published there), runs the caller's script, and
  # reboots once if a new kernel was installed.
  user_data = <<-EOT
    #!/bin/bash
    set -uo pipefail
    dnf -y upgrade --releasever=latest
    ${var.user_data == null ? "" : var.user_data}
    dnf needs-restarting -r || systemctl reboot
  EOT
}

# Access is through SSM Session Manager only: no inbound rules, no SSH key, no public IP.
resource "aws_security_group" "bastion" {
  name_prefix = "${var.name}-"
  description = "Bastion: no inbound, all outbound. Managed by terrform-modules bastion."
  vpc_id      = var.vpc_id
  tags        = local.tags

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_launch_template" "bastion" {
  name                   = var.name
  image_id               = "resolve:ssm:${var.ami_ssm_parameter}"
  instance_type          = var.instance_type
  update_default_version = true
  user_data              = base64encode(local.user_data)

  iam_instance_profile {
    name = var.instance_profile_name
  }

  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false
    delete_on_termination       = true
    security_groups             = concat([aws_security_group.bastion.id], var.additional_security_group_ids)
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = var.root_volume_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  dynamic "tag_specifications" {
    for_each = ["instance", "volume", "network-interface"]
    content {
      resource_type = tag_specifications.value
      tags          = local.tags
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = strcontains(var.ami_ssm_parameter, "arm64") == can(regex("^[a-z]+[0-9]+[a-z]*g[a-z]*\\.", var.instance_type))
      error_message = "The arm64 AMI needs a Graviton instance type (t4g, m7g, ...), and the x86_64 AMI needs a non-Graviton one."
    }
  }
}

# At most one instance. On demand (the default) it starts at zero and someone
# sets the desired capacity to 1 when they need the bastion; always_on keeps one
# running. Replacements launch the new instance before terminating the old one.
resource "aws_autoscaling_group" "bastion" {
  name                      = var.name
  min_size                  = var.always_on ? 1 : 0
  max_size                  = 1
  desired_capacity          = var.always_on ? 1 : 0
  vpc_zone_identifier       = var.subnet_ids
  max_instance_lifetime     = var.max_instance_lifetime_days * 86400
  health_check_type         = "EC2"
  default_instance_warmup   = 300
  wait_for_capacity_timeout = "15m"

  launch_template {
    id      = aws_launch_template.bastion.id
    version = aws_launch_template.bastion.latest_version
  }

  instance_maintenance_policy {
    min_healthy_percentage = 100
    max_healthy_percentage = 200
  }

  # A changed launch template (instance type, user data, tags, ...) rolls out right away.
  instance_refresh {
    strategy = "Rolling"
  }

  dynamic "tag" {
    for_each = local.tags
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  # Starting and stopping the bastion changes desired capacity outside
  # Terraform; an apply must not undo that.
  lifecycle {
    ignore_changes = [desired_capacity]
  }
}

# On demand: stop the bastion every evening so a forgotten one doesn't keep running.
resource "aws_autoscaling_schedule" "auto_stop" {
  count = !var.always_on && var.auto_stop_schedule != null ? 1 : 0

  scheduled_action_name  = "auto-stop"
  autoscaling_group_name = aws_autoscaling_group.bastion.name
  recurrence             = var.auto_stop_schedule
  time_zone              = var.schedule_timezone
  min_size               = 0
  max_size               = 1
  desired_capacity       = 0
}

# Always on: weekly replacement at a fixed time, so it doesn't drift into
# working hours. On demand, every start is already a fresh instance.
resource "aws_iam_role" "scheduler" {
  count = var.always_on ? 1 : 0

  name_prefix = "${substr(var.name, 0, 20)}-replace-"
  tags        = var.tags
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  count = var.always_on ? 1 : 0

  name = "start-instance-refresh"
  role = aws_iam_role.scheduler[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "autoscaling:StartInstanceRefresh"
      Resource = aws_autoscaling_group.bastion.arn
    }]
  })
}

resource "aws_scheduler_schedule" "replace" {
  count = var.always_on ? 1 : 0

  name                         = "${var.name}-replace"
  description                  = "Replace bastion ${var.name} with a fresh instance on the newest AMI."
  schedule_expression          = var.replacement_schedule
  schedule_expression_timezone = var.schedule_timezone

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:autoscaling:startInstanceRefresh"
    role_arn = aws_iam_role.scheduler[0].arn
    input = jsonencode({
      AutoScalingGroupName = aws_autoscaling_group.bastion.name
      Strategy             = "Rolling"
    })
  }
}

data "aws_caller_identity" "current" {}
