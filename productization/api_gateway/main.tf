# api_gateway/main.tf - creates HTTP API backed by Lambda
terraform {
  required_providers { aws = { source = "hashicorp/aws", version = "~> 5.0" } }
}
provider "aws" { region = var.region }
variable "region" { default = "us-east-1" }
variable "lambda_zip_path" { default = "../service_package/service_api.zip" }

# NOTE: For brevity, IAM role is assumed present. For production include role creation here.
resource "aws_lambda_function" "api" {
  function_name = "predictive-autoscaling-api"
  filename = var.lambda_zip_path
  handler = "lambda_api.handler"
  runtime = "python3.11"
  role = var.lambda_role_arn # pass in via vars or use infra module output
}

resource "aws_apigatewayv2_api" "http" {
  name = "predictive-autoscaling-http"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "int" {
  api_id = aws_apigatewayv2_api.http.id
  integration_type = "AWS_PROXY"
  integration_uri = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "route" {
  api_id = aws_apigatewayv2_api.http.id
  route_key = "GET /forecast"
  target = "integrations/${aws_apigatewayv2_integration.int.id}"
}

output "api_endpoint" { value = aws_apigatewayv2_api.http.api_endpoint }
