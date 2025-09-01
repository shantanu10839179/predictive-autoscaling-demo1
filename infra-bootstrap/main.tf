# infra-bootstrap/main.tf - annotated
# This module bootstraps the networking and minimal IAM roles used by the demo.
# PLEASE review and adapt CIDR ranges, tags, and policies to your org policy before applying.

terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
  required_version = ">= 1.5.0"
}

provider "aws" {
  region = var.region
}

# --------------------- VPC ---------------------
# Create a VPC to run the demo - other resources will be attached here.
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr
  enable_dns_support = true
  enable_dns_hostnames = true
  tags = { Name = "${var.project}-vpc" }
}

# --------------------- Availability Zones ---------------------
data "aws_availability_zones" "available" {}

# --------------------- Public Subnets ---------------------
# Two public subnets (demo-friendly). For production increase AZ coverage as needed.
resource "aws_subnet" "public" {
  count = 2
  vpc_id = aws_vpc.main.id
  cidr_block = cidrsubnet(aws_vpc.main.cidr_block, 8, count.index)
  availability_zone = element(data.aws_availability_zones.available.names, count.index)
  map_public_ip_on_launch = true
  tags = { Name = "${var.project}-public-${count.index}" }
}

# --------------------- Private Subnets ---------------------
resource "aws_subnet" "private" {
  count = 2
  vpc_id = aws_vpc.main.id
  cidr_block = cidrsubnet(aws_vpc.main.cidr_block, 8, count.index + 10)
  availability_zone = element(data.aws_availability_zones.available.names, count.index)
  tags = { Name = "${var.project}-private-${count.index}" }
}

# --------------------- Internet Gateway & NAT ---------------------
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "${var.project}-igw" }
}

# EIP and NAT gateway (demo-friendly - single NAT). For HA use one NAT per AZ.
resource "aws_eip" "nat" {
  vpc = true
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id = aws_subnet.public[0].id
  depends_on = [aws_internet_gateway.igw]
  tags = { Name = "${var.project}-nat" }
}

# --------------------- Route Tables ---------------------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route { cidr_block = "0.0.0.0/0", gateway_id = aws_internet_gateway.igw.id }
  tags = { Name = "${var.project}-public-rt" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  route { cidr_block = "0.0.0.0/0", nat_gateway_id = aws_nat_gateway.nat.id }
  tags = { Name = "${var.project}-private-rt" }
}

resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)
  subnet_id = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count = length(aws_subnet.private)
  subnet_id = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# --------------------- Security Groups ---------------------
# ALB security group: allows inbound HTTP from the world
resource "aws_security_group" "alb" {
  name = "${var.project}-alb-sg"
  description = "ALB security group - allows inbound HTTP"
  vpc_id = aws_vpc.main.id
  ingress {
    from_port = 80; to_port = 80; protocol = "tcp"; cidr_blocks = ["0.0.0.0/0"]
  }
  egress { from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"] }
  tags = { Name = "${var.project}-alb-sg" }
}

# ECS tasks SG: only allows traffic from ALB SG to task port
resource "aws_security_group" "ecs" {
  name = "${var.project}-ecs-sg"
  description = "ECS tasks security group - allow traffic from ALB"
  vpc_id = aws_vpc.main.id
  ingress {
    from_port = 80; to_port = 80; protocol = "tcp"; security_groups = [aws_security_group.alb.id]
  }
  egress { from_port = 0; to_port = 0; protocol = "-1"; cidr_blocks = ["0.0.0.0/0"] }
  tags = { Name = "${var.project}-ecs-sg" }
}

# --------------------- IAM Roles ---------------------
# ECS Task Execution Role: required by Fargate to pull images from ECR and write logs
data "aws_iam_policy_document" "ecs_assume" {
  statement { effect = "Allow" principals { type = "Service" identifiers = ["ecs-tasks.amazonaws.com"] } actions = ["sts:AssumeRole"] }
}

resource "aws_iam_role" "ecs_task_execution" {
  name = "${var.project}-ecs-exec-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_exec_attach" {
  role = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Lambda Execution Role
data "aws_iam_policy_document" "lambda_assume" {
  statement { effect = "Allow" principals { type = "Service" identifiers = ["lambda.amazonaws.com"] } actions = ["sts:AssumeRole"] }
}

resource "aws_iam_role" "lambda_exec" {
  name = "${var.project}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# --------------------- Outputs ---------------------
output "vpc_id" { value = aws_vpc.main.id }
output "public_subnets" { value = [for s in aws_subnet.public : s.id] }
output "private_subnets" { value = [for s in aws_subnet.private : s.id] }
output "alb_sg_id" { value = aws_security_group.alb.id }
output "ecs_sg_id" { value = aws_security_group.ecs.id }
output "ecs_task_exec_role_arn" { value = aws_iam_role.ecs_task_execution.arn }
output "lambda_role_arn" { value = aws_iam_role.lambda_exec.arn }
