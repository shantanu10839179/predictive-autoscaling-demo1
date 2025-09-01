# Code Flow & Execution Sequence (Phases 0-4)

Phase-0 (infra-bootstrap):
- terraform init && terraform apply -> creates VPC, subnets, SGs, IAM roles.
- Outputs: vpc_id, public_subnets, private_subnets, alb_sg_id, ecs_sg_id, ecs_task_exec_role_arn, lambda_role_arn

Phase-1 (python-demo):
- scripts/run_demo.py
  - calls src.generator.generate_series() -> returns history list
  - selects last window -> calls src.forecast.predict_next(history)
    - predict_next calls simple_exponential_smoothing() and build_daily_indices()
  - calls src.forecast.plan_capacity(predictions) -> returns desired tasks + explain
  - src.explain_writer.write_explain() persists explain.json for review

Phase-2 (multi-service-demo/terraform):
- Option A: module "infra" creates infra and returns outputs; ECS/ALB/Lambda resources created in same run.
- Option B: run infra-bootstrap independently and copy outputs into multi-service terraform variables.
- Lambda predictor runs (scheduled) and writes PredictedRPS custom metric; Application Auto Scaling consumes this metric and adjusts ECS desired count.

Phase-3 (CI/CD):
- GitHub Actions runs on push/PR: validate python (smoke) and terraform validate for the infra/service modules.

Phase-4 (Productization):
- API Gateway exposes GET /forecast -> Lambda (service_package/service_api.zip).
- This endpoint can be used by operators, dashboards, or automation to fetch capacity suggestions.
