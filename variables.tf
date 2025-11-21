variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "us-east-1"
}

variable "ami_id" {
  description = "AMI ID for Ubuntu 22.04 LTS"
  type        = string
  default     = "ami-0261755bbcb8c4a84" # Ubuntu 22.04 LTS in us-east-1
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t2.medium" # Recommended for PeerTube
}

variable "key_name" {
  description = "Name of the SSH key pair to use"
  type        = string
}

variable "private_key_path" {
  description = "Path to the private key file for SSH access"
  type        = string
}

variable "admin_email" {
  description = "Email address for PeerTube admin"
  type        = string
  default     = "admin@example.com"
}