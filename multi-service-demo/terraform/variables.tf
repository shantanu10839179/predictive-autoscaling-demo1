# variables.tf - inputs for multi-service-demo
variable "region" { type = string, default = "us-east-1" }
variable "project" { type = string, default = "predictive-autoscaling-demo" }
# Image URI must be provided to deploy the container
variable "image_uri" { type = string, default = "" }
variable "desired_count" { type = number, default = 2 }
variable "min_capacity" { type = number, default = 1 }
variable "max_capacity" { type = number, default = 10 }
