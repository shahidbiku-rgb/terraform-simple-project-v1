terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {} # Backend config is in backend-config.hcl
}

provider "aws" {
  region = var.aws_region
}

# ============================================================================
# LOCALS
# ============================================================================
locals {
  # This creates stable AZ mappings for our subnets
  # It maps keys "a", "b", etc., to the first, second, etc., available AZs
  public_subnet_az_map = {
    for k, v in var.public_subnet_cidrs : k => data.aws_availability_zones.available.names[index(keys(var.public_subnet_cidrs), k)]
  }
  private_subnet_az_map = {
    for k, v in var.private_subnet_cidrs : k => data.aws_availability_zones.available.names[index(keys(var.private_subnet_cidrs), k)]
  }
}

# ============================================================================
# DATA SOURCES
# ============================================================================

data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

# ============================================================================
# VPC & CORE NETWORKING
# ============================================================================

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name        = "${var.environment}-vpc"
    Environment = var.environment
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "${var.environment}-igw"
    Environment = var.environment
  }
}

# ============================================================================
# PUBLIC SUBNETS & ROUTING (Refactored with for_each)
# ============================================================================

resource "aws_subnet" "public" {
  for_each                = var.public_subnet_cidrs
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value
  availability_zone       = local.public_subnet_az_map[each.key]
  map_public_ip_on_launch = true

  tags = {
    Name        = "${var.environment}-public-subnet-${each.key}"
    Environment = var.environment
    Type        = "Public"
  }
}

resource "aws_route_table" "public" {
  for_each = aws_subnet.public # Create one RT per public subnet
  vpc_id   = aws_vpc.main.id

  tags = {
    Name        = "${var.environment}-public-rt-${each.key}"
    Environment = var.environment
  }
}

resource "aws_route" "public_igw" {
  for_each               = aws_route_table.public
  route_table_id         = each.value.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public[each.key].id
}

# ============================================================================
# PRIVATE SUBNETS & ROUTING (Refactored with for_each)
# ============================================================================

resource "aws_subnet" "private" {
  for_each          = var.private_subnet_cidrs
  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value
  availability_zone = local.private_subnet_az_map[each.key]

  tags = {
    Name        = "${var.environment}-private-subnet-${each.key}"
    Environment = var.environment
    Type        = "Private"
  }
}

resource "aws_route_table" "private" {
  for_each = aws_subnet.private
  vpc_id   = aws_vpc.main.id

  tags = {
    Name        = "${var.environment}-private-rt-${each.key}"
    Environment = var.environment
  }
}

resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[each.key].id
}

# ============================================================================
# SECURITY GROUPS (No changes needed)
# ============================================================================

resource "aws_security_group" "public_ec2" {
  name_prefix = "${var.environment}-public-ec2-"
  description = "Security group for public EC2 instance"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # NOTE: Restrict in production
  }
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = {
    Name        = "${var.environment}-public-ec2-sg"
    Environment = var.environment
  }
}

resource "aws_security_group" "private_ec2" {
  name_prefix = "${var.environment}-private-ec2-"
  description = "Security group for private EC2 instance"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = {
    Name        = "${var.environment}-private-ec2-sg"
    Environment = var.environment
  }
}

# ============================================================================
# EC2 INSTANCES (Optimized with variables and stable subnet IDs)
# ============================================================================

resource "aws_instance" "public_ec2" {
  count         = var.public_instance_count //  changed to 3 
  ami           = data.aws_ami.amazon_linux_2.id
  instance_type = var.public_instance_type
  # This logic distributes 3 instances across your 2 subnets (0, 1, 0)
  subnet_id = aws_subnet.public[keys(var.public_subnet_cidrs)[count.index % length(var.public_subnet_cidrs)]].id

  vpc_security_group_ids = [aws_security_group.public_ec2.id]

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.ec2_volume_size
    iops                  = var.ec2_volume_iops
    throughput            = var.ec2_volume_throughput
    delete_on_termination = true
    encrypted             = true

    tags = {
      Name        = "${var.environment}-public-ec2-root-volume"
      Environment = var.environment
    }
  }
  monitoring = true
  tags = {
    Name        = "Terraform-EC2-Public-${count.index + 1}"
    Environment = var.environment
    Type        = "Public"
    Owner       = "biku.shah"
    purpose     = "test"
    Upgrade     = "test"
  }
}

resource "aws_instance" "private_ec2" {
  count         = var.private_instance_count # ADDED count = 2
  ami           = data.aws_ami.amazon_linux_2.id
  instance_type = var.private_instance_type
  # This logic distributes 2 instances across your 2 subnets (0, 1)
  subnet_id              = aws_subnet.private[keys(var.private_subnet_cidrs)[count.index % length(var.private_subnet_cidrs)]].id
  vpc_security_group_ids = [aws_security_group.private_ec2.id]

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.ec2_volume_size
    iops                  = var.ec2_volume_iops
    throughput            = var.ec2_volume_throughput
    delete_on_termination = true
    encrypted             = true

    tags = {
      Name        = "${var.environment}-private-ec2-root-volume"
      Environment = var.environment
    }
  }
  monitoring = true
  tags = {
    Name        = "Terraform-EC2-Private-${count.index + 1}"
    Environment = var.environment
    Type        = "Private"
    Owner       = "biku.shah"
    purpose     = "test"
    Upgrade     = "test"
  }
}

# ============================================================================
# ELASTIC IP (No changes needed)
# ============================================================================

resource "aws_eip" "public_ec2" {
  count    = var.public_instance_count
  instance = aws_instance.public_ec2[count.index].id
  domain   = "vpc"

  tags = {
    Name        = "Terraform-EIP-${count.index + 1}"
    Environment = var.environment
  }

  depends_on = [aws_internet_gateway.main]
}
