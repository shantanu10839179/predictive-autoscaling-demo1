# variables.tf - inputs for infra-bootstrap
variable "region" { type = string, default = "us-east-1" }
variable "project" { type = string, default = "predictive-autoscaling-demo" }
variable "vpc_cidr" { type = string, default = "10.0.0.0/16" }
