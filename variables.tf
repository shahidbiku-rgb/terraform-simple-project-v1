variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "development"
}

# --- VPC ---
variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Map of CIDR blocks for public subnets. Keys are logical names (e.g., 'a', 'b')."
  type        = map(string)
  default = {
    "a" = "10.0.1.0/24"
    "b" = "10.0.2.0/24"
  }
}

variable "private_subnet_cidrs" {
  description = "Map of CIDR blocks for private subnets. Keys are logical names (e.g., 'a', 'b')."
  type        = map(string)
  default = {
    "a" = "10.0.10.0/24"
    "b" = "10.0.11.0/24"
  }
}

# --- EC2 ---
variable "public_instance_type" {
  description = "Instance type for the public EC2 instance"
  type        = string
  default     = "t2.micro"
}

variable "private_instance_type" {
  description = "Instance type for the private EC2 instance"
  type        = string
  default     = "t3a.small"
}

variable "ec2_volume_size" {
  description = "Root volume size for EC2 instances"
  type        = number
  default     = 20
}

variable "ec2_volume_iops" {
  description = "Root volume IOPS (for gp3)"
  type        = number
  default     = 4000
}

variable "ec2_volume_throughput" {
  description = "Root volume throughput (for gp3)"
  type        = number
  default     = 200
}
# ... (all your other variables) ...

variable "public_instance_count" {
  description = "Number of public EC2 instances to create."
  type        = number
  default     = 1
}

variable "private_instance_count" {
  description = "Number of private EC2 instances to create."
  type        = number
  default     = 1
}
