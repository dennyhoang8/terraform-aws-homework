variable "aws_region" {
  description = "AWS region for this deployment."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for AWS resource names. Use a unique prefix within your account and region."
  type        = string
  default     = "terraform-hw"

  validation {
    condition     = can(regex("^[a-z]([a-z0-9]|-[a-z0-9]){1,19}$", var.project_name))
    error_message = "Use 2 to 20 lowercase characters, starting with a letter. Hyphens must be followed by a letter or digit."
  }
}

variable "instance1_name" {
  description = "Name tag for the EC2 instance in the first public subnet."
  type        = string
  default     = "web-server-1"
}

variable "instance2_name" {
  description = "Name tag for the EC2 instance in the second public subnet."
  type        = string
  default     = "web-server-2"
}
