# outputs.tf - key outputs for downstream modules
output "vpc_id" { value = aws_vpc.main.id }
output "public_subnets" { value = [for s in aws_subnet.public : s.id] }
output "private_subnets" { value = [for s in aws_subnet.private : s.id] }
output "alb_sg_id" { value = aws_security_group.alb.id }
output "ecs_sg_id" { value = aws_security_group.ecs.id }
output "ecs_task_exec_role_arn" { value = aws_iam_role.ecs_task_execution.arn }
output "lambda_role_arn" { value = aws_iam_role.lambda_exec.arn }
