output "autoscaling_group_name" {
  description = "Auto Scaling group that keeps the bastion running. The instance ID changes at every replacement; look it up by this group (see README)."
  value       = aws_autoscaling_group.bastion.name
}

output "security_group_id" {
  description = "The bastion's security group. Allow it on targets in the same VPC or reachable by security-group reference; the private IP changes at every replacement. Its egress is managed inline, so don't attach separate egress rule resources to it."
  value       = aws_security_group.bastion.id
}

output "launch_template_id" {
  description = "Launch template used by the Auto Scaling group."
  value       = aws_launch_template.bastion.id
}

output "start_command" {
  description = "Starts the bastion (on demand). The instance is ready for Session Manager in about two minutes."
  value       = "aws autoscaling set-desired-capacity --auto-scaling-group-name ${aws_autoscaling_group.bastion.name} --desired-capacity 1"
}

output "stop_command" {
  description = "Stops (terminates) the bastion when on demand."
  value       = "aws autoscaling set-desired-capacity --auto-scaling-group-name ${aws_autoscaling_group.bastion.name} --desired-capacity 0"
}
