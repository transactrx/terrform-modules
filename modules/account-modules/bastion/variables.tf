variable "name" {
  description = "Bastion name, used for the Name tag, Auto Scaling group, launch template and security group."
  type        = string
}

variable "vpc_id" {
  description = "VPC the bastion runs in."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets to launch in. They need outbound access to SSM and the Amazon Linux repositories (NAT or transit gateway)."
  type        = list(string)
}

variable "instance_profile_name" {
  description = "Instance profile with AmazonSSMManagedInstanceCore, e.g. module.bastion_role.instance_profile."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type. Use t3.micro or larger; dnf runs out of memory on nano types."
  type        = string
  default     = "t3.micro"
}

variable "always_on" {
  description = "false (default): no instance runs until someone starts one (see the start_command output), and auto_stop_schedule stops it. true: one instance always runs and is replaced on replacement_schedule."
  type        = bool
  default     = false
}

variable "auto_stop_schedule" {
  description = "On demand only: when a running bastion is stopped, as a Unix cron expression (minute hour day month weekday) in schedule_timezone. Default 19:00 every day. null never stops it automatically."
  type        = string
  default     = "0 19 * * *"

  validation {
    condition     = var.auto_stop_schedule == null || length(split(" ", trimspace(coalesce(var.auto_stop_schedule, "x")))) == 5
    error_message = "auto_stop_schedule must be a five-field Unix cron expression, e.g. \"0 19 * * *\", or null."
  }
}

variable "replacement_schedule" {
  description = "Always on only: when the bastion is replaced with a fresh instance, as an EventBridge Scheduler cron expression in schedule_timezone. Pick a time nobody is connected; replacement ends open sessions."
  type        = string
  default     = "cron(0 6 ? * SUN *)"

  validation {
    condition     = can(regex("^cron\\(", var.replacement_schedule))
    error_message = "replacement_schedule must be a cron(...) expression."
  }
}

variable "schedule_timezone" {
  description = "Time zone for auto_stop_schedule and replacement_schedule."
  type        = string
  default     = "America/New_York"
}

variable "max_instance_lifetime_days" {
  description = "Backstop: AWS replaces any instance older than this many days (1-365), e.g. a missed weekly replacement or an on-demand bastion with auto-stop turned off."
  type        = number
  default     = 8

  validation {
    condition     = var.max_instance_lifetime_days >= 1 && var.max_instance_lifetime_days <= 365
    error_message = "max_instance_lifetime_days must be between 1 and 365."
  }
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter that names the Amazon Linux 2023 AMI. It is resolved at every launch. Use the arm64 parameter only with a Graviton instance type (t4g, m7g, ...)."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"

  validation {
    condition     = can(regex("^/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-(x86_64|arm64)$", var.ami_ssm_parameter))
    error_message = "ami_ssm_parameter must be an Amazon Linux 2023 kernel-default parameter (x86_64 or arm64); the boot update script and root device assume AL2023."
  }
}

variable "root_volume_size" {
  description = "Root volume size in GiB."
  type        = number
  default     = 8
}

variable "user_data" {
  description = "Optional shell script (bash, no #! line needed) run at every launch after the OS update, to install tools the bastion needs. Anything else on the instance is lost at each replacement."
  type        = string
  default     = null
}

variable "additional_security_group_ids" {
  description = "Extra security groups to attach, e.g. ones that databases already allow."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Extra tags for the instance, its volume and the module's resources."
  type        = map(string)
  default     = {}
}
