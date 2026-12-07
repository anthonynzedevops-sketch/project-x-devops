output "instance_id" {
  description = "Project X EC2 instance ID"
  value       = aws_instance.project_x.id
}

output "public_ip" {
  description = "Project X public IP address"
  value       = aws_instance.project_x.public_ip
}

output "public_dns" {
  description = "Project X public DNS"
  value       = aws_instance.project_x.public_dns
}

output "security_group_id" {
  description = "Project X security group ID"
  value       = aws_security_group.project_x.id
}
