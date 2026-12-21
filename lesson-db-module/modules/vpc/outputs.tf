output "vpc_id" {
  description = "Ідентифікатор VPC."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Ідентифікатори трьох публічних підмереж у порядку вхідних CIDR."
  value       = [for cidr in var.public_subnets : aws_subnet.public[cidr].id if contains(keys(aws_subnet.public), cidr)]
}

output "private_subnet_ids" {
  description = "Ідентифікатори трьох приватних підмереж у порядку вхідних CIDR."
  value       = [for cidr in var.private_subnets : aws_subnet.private[cidr].id if contains(keys(aws_subnet.private), cidr)]
}

output "nat_gateway_id" {
  description = "Ідентифікатор NAT Gateway для приватних підмереж."
  value       = try(aws_nat_gateway.this[0].id, null)
}
