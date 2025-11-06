output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "Public Subnet IDs"
  # values() turns the map of subnets into a list of subnet objects
  value = values(aws_subnet.public)[*].id
}

output "private_subnet_ids" {
  description = "Private Subnet IDs"
  value       = values(aws_subnet.private)[*].id
}

output "public_ec2_id" {
  description = "List of Public EC2 Instance IDs"
  value       = aws_instance.public_ec2[*].id # <-- CORRECTED
}

output "private_ec2_id" {
  description = "List of Private EC2 Instance IDs"
  value       = aws_instance.private_ec2[*].id # <-- CORRECTED
}

output "public_ec2_eip" {
  description = "List of Elastic IPs of Public EC2 Instances"
  value       = aws_eip.public_ec2[*].public_ip # <-- CORRECTED
}
# ... (your other outputs were already perfect)
output "private_ec2_private_ip" {
  description = "List of Private IPs of Private EC2 Instances"
  value       = aws_instance.private_ec2[*].private_ip # <-- CORRECTED
}
