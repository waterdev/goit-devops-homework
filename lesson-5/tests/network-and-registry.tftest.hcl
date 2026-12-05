mock_provider "aws" {}

run "vpc_routes_and_subnets" {
  command = plan

  module {
    source = "./modules/vpc"
  }

  variables {
    vpc_cidr_block     = "10.0.0.0/16"
    public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
    private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
    availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
    vpc_name           = "lesson-5-test"
  }

  assert {
    condition = (
      length(aws_subnet.public) == 3 && length(aws_subnet.private) == 3
      && alltrue([for subnet in aws_subnet.public : subnet.map_public_ip_on_launch])
      && alltrue([for subnet in aws_subnet.private : !subnet.map_public_ip_on_launch])
      && length(aws_route_table_association.public) == 3 && length(aws_route_table_association.private) == 3
    )
    error_message = "The VPC must have three public and three private subnets and explicit route table associations."
  }

  assert {
    condition = (
      aws_route.public_default.destination_cidr_block == "0.0.0.0/0"
      && aws_route.private_default.destination_cidr_block == "0.0.0.0/0"
      && aws_nat_gateway.this.connectivity_type == "public"
    )
    error_message = "The route tables need IPv4 default routes and the NAT gateway needs public connectivity."
  }
}

run "private_ecr_scans_and_scopes_access" {
  command = plan

  module {
    source = "./modules/ecr"
  }

  variables {
    ecr_name                 = "lesson-5-test"
    repository_principal_arn = "arn:aws:iam::123456789012:root"
  }

  assert {
    condition     = aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push
    error_message = "Scan on push must be enabled."
  }

  assert {
    condition = (
      jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Principal.AWS == var.repository_principal_arn
      && contains(jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Action, "ecr:PutImage")
      && contains(jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Action, "ecr:BatchGetImage")
      && !contains(jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Action, "ecr:*")
    )
    error_message = "The repository policy must delegate specific push and pull actions to the intended account."
  }
}
