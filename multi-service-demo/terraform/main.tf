# multi-service-demo/main.tf (annotated)
# This file wires an ECS Fargate service behind an ALB and a Lambda forecaster which can update Application Auto Scaling.
# It supports two modes:
#  - Integrated: use module ../infra-bootstrap to create infra first (recommended for quick demos)
#  - Modular: run infra-bootstrap separately and paste outputs into terraform.tfvars
#
# IMPORTANT: Replace var.image_uri with your ECR image URI or use a public image for demos.

provider "aws" { region = var.region }

# Use the infra-bootstrap module if you prefer one-step apply (Integrated mode)
module "infra" {
  source = "../../infra-bootstrap"
  project = var.project
  region = var.region
  vpc_cidr = "10.0.0.0/16"
}

# Locals: gather infra outputs for convenient references
locals {
  vpc_id = module.infra.vpc_id
  public_subnets = module.infra.public_subnets
  private_subnets = module.infra.private_subnets
  alb_sg = module.infra.alb_sg_id
  ecs_sg = module.infra.ecs_sg_id
  ecs_task_exec_role_arn = module.infra.ecs_task_exec_role_arn
  lambda_role_arn = module.infra.lambda_role_arn
}

# ------------------ ECS Cluster ------------------
resource "aws_ecs_cluster" "main" {
  name = "${var.project}-cluster"
  capacity_providers = ["FARGATE"]
  setting { name = "containerInsights", value = "enabled" } # helpful for monitoring
  tags = { Name = "${var.project}-cluster" }
}

# ------------------ ALB (Application Load Balancer) ------------------
resource "aws_lb" "alb" {
  name = "${var.project}-alb"
  internal = false
  load_balancer_type = "application"
  subnets = local.public_subnets
  security_groups = [local.alb_sg]
  tags = { Name = "${var.project}-alb" }
}

# Target group for ECS service (HTTP health checks on /health)
resource "aws_lb_target_group" "tg" {
  name = "${var.project}-tg"
  port = 80
  protocol = "HTTP"
  target_type = "ip" # Fargate uses ip targets
  vpc_id = local.vpc_id
  health_check { path = "/", matcher = "200-399", interval = 30, healthy_threshold = 2, unhealthy_threshold = 2 }
  tags = { Name = "${var.project}-tg" }
}

# Listener to forward HTTP 80 -> target group
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.alb.arn
  port = 80
  protocol = "HTTP"
  default_action { type = "forward", target_group_arn = aws_lb_target_group.tg.arn }
}

# ------------------ Task Definition ------------------
# Create a Fargate task definition referencing var.image_uri. COMMENTS explain key fields.
resource "aws_ecs_task_definition" "task" {
  family = "${var.project}-task"
  network_mode = "awsvpc"           # required for Fargate
  requires_compatibilities = ["FARGATE"]
  cpu = "512"                       # 0.5 vCPU
  memory = "1024"                   # 1GB RAM
  execution_role_arn = local.ecs_task_exec_role_arn
  container_definitions = jsonencode([{
    name = "app"
    image = var.image_uri           # MUST be set in terraform.tfvars
    portMappings = [{ containerPort = 80, hostPort = 80, protocol = "tcp" }]
    essential = true
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group" = "/ecs/${var.project}"
        "awslogs-region" = var.region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

# ------------------ ECS Service ------------------
resource "aws_ecs_service" "service" {
  name = "${var.project}-service"
  cluster = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.task.arn
  desired_count = var.desired_count
  launch_type = "FARGATE"
  network_configuration {
    subnets = local.private_subnets
    security_groups = [local.ecs_sg]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.tg.arn
    container_name = "app"
    container_port = 80
  }
  depends_on = [aws_lb_listener.http]
}

# ------------------ Lambda Forecaster ------------------
# Lambda will be a simple function (packaged zip in productization/service_package)
resource "aws_lambda_function" "predictor" {
  function_name = "${var.project}-predictor"
  filename = "../../productization/service_package/service_api.zip" # use lambda zip created in productization
  handler = "lambda_api.handler"
  runtime = "python3.11"
  role = local.lambda_role_arn
  timeout = 30
  environment { variables = { CLUSTER = aws_ecs_cluster.main.name, SERVICE = aws_ecs_service.service.name } }
}

# EventBridge rule to run predictor on schedule (every 5 minutes)
resource "aws_cloudwatch_event_rule" "every_5m" {
  name = "${var.project}-5m"
  schedule_expression = "rate(5 minutes)"
}

resource "aws_cloudwatch_event_target" "predictor_target" {
  rule = aws_cloudwatch_event_rule.every_5m.name
  arn = aws_lambda_function.predictor.arn
}

# Permission for EventBridge to invoke Lambda
resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id = "AllowEventBridgeInvoke"
  action = "lambda:InvokeFunction"
  function_name = aws_lambda_function.predictor.function_name
  principal = "events.amazonaws.com"
  source_arn = aws_cloudwatch_event_rule.every_5m.arn
}

# ------------------ App Auto Scaling Target (ECS service) ------------------
# Resource id format: service/<cluster-name>/<service-name>
resource "aws_appautoscaling_target" "ecs_target" {
  max_capacity = var.max_capacity
  min_capacity = var.min_capacity
  resource_id = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.service.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace = "ecs"
}

# For demonstration, we create a target tracking policy (example using a custom metric 'PredictedRPS')
resource "aws_appautoscaling_policy" "target_tracking_predicted" {
  name = "${var.project}-predicted-tracking"
  policy_type = "TargetTrackingScaling"
  resource_id = aws_appautoscaling_target.ecs_target.resource_id
  scalable_dimension = aws_appautoscaling_target.ecs_target.scalable_dimension
  service_namespace = aws_appautoscaling_target.ecs_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification { predefined_metric_type = "DynamoDBReadCapacityUtilization" } # placeholder - replace with custom metric spec
    target_value = 50.0
    scale_in_cooldown = 60
    scale_out_cooldown = 60
  }
}

# ------------------ Outputs ------------------
output "alb_dns" { value = aws_lb.alb.dns_name }
output "ecs_cluster" { value = aws_ecs_cluster.main.id }
output "ecs_service" { value = aws_ecs_service.service.id }
output "predictor_lambda" { value = aws_lambda_function.predictor.arn }
