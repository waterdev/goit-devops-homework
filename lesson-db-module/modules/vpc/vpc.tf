resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = var.vpc_name }
}

resource "aws_subnet" "public" {
  for_each = { for index, cidr in var.public_subnets : cidr => var.availability_zones[index] }

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.key
  availability_zone       = each.value
  map_public_ip_on_launch = true

  tags = {
    Name                     = "${var.vpc_name}-public-${each.value}"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "private" {
  for_each = { for index, cidr in var.private_subnets : cidr => var.availability_zones[index] }

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.key
  availability_zone       = each.value
  map_public_ip_on_launch = false

  tags = {
    Name                              = "${var.vpc_name}-private-${each.value}"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.vpc_name}-igw" }
}

resource "aws_eip" "nat" {
  count  = var.enable_nat_gateway ? 1 : 0
  domain = "vpc"
  tags   = { Name = "${var.vpc_name}-nat-ip" }
}

resource "aws_nat_gateway" "this" {
  count             = var.enable_nat_gateway ? 1 : 0
  connectivity_type = "public"
  allocation_id     = aws_eip.nat[0].id
  subnet_id         = aws_subnet.public[var.public_subnets[0]].id

  depends_on = [aws_internet_gateway.this]

  tags = { Name = "${var.vpc_name}-nat" }
}
