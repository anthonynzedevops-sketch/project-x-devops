variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "eu-north-1"
}

variable "instance_type" {
  description = "EC2 instance size"
  type        = string
  default     = "t3.small"
}

variable "key_name" {
  description = "Existing AWS EC2 key pair"
  type        = string
  default     = "test"
}

variable "ssh_cidr" {
  description = "Your public IP address for SSH and Grafana access"
  type        = string
  default     = "102.90.103.245/32"
}
