# Function & Method Mapping (When each is called, what variables they use)

## Python (Phase-1)
- src/generator.generate_series(start, periods, step_minutes, base_rps, noise_sigma)
  - Called by: scripts/run_demo.py (startup)
  - Inputs: start datetime, periods (int)
  - Returns: List[(ts, rps)]
  - Stores: local variables daily, weekly, trend, expected, noise, observed

- src/forecast.simple_exponential_smoothing(values, alpha)
  - Called by: src/forecast.predict_next()
  - Inputs: list of floats (RPS history), alpha smoothing factor
  - Returns: list of smoothed levels

- src/forecast.build_daily_indices(history)
  - Called by: src/forecast.predict_next()
  - Inputs: history list of (ts, rps)
  - Returns: dict minute_of_day -> seasonal multiplier

- src/forecast.predict_next(history, horizon_steps, alpha)
  - Called by: scripts/run_demo.py
  - Sequence: builds indices -> smooths history -> computes base_level -> applies seasonal indices -> returns predictions + explain
  - Explain payload contains: alpha, horizon_steps, indices_sample, smoothed_tail, base_level, predictions_head

- src/forecast.plan_capacity(predictions, rps_per_task, target_utilization, headroom_pct, min_tasks, max_tasks)
  - Called by: scripts/run_demo.py
  - Inputs: predictions list, rps_per_task (int), target_utilization (float), headroom_pct (float)
  - Returns: {'desired_tasks': int, 'explain': {...}} containing raw_needed, with_headroom, bounded values

## Terraform (Phase-0/2)
- infra-bootstrap outputs: vpc_id, public_subnets, private_subnets, alb_sg_id, ecs_sg_id, ecs_task_exec_role_arn, lambda_role_arn
  - Consumed by: multi-service-demo/main.tf via module.infra outputs

- multi-service-demo resources order (logical):
  1. aws_ecs_cluster (no infra dependency)
  2. aws_lb (requires public_subnets)
  3. aws_lb_target_group & aws_lb_listener (require alb)
  4. aws_ecs_task_definition (needs ecs_task_exec_role ARN)
  5. aws_ecs_service (depends on cluster, task_definition, target_group)
  6. aws_lambda_function (the predictor; depends on lambda role)
  7. aws_cloudwatch_event_rule + target (schedules lambda)
  8. aws_appautoscaling_target (targets ECS service) and aws_appautoscaling_policy

## CI/CD (Phase-3)
- .github/workflows/ci.yml:
  - Runs on push/PR; checks out code; runs python smoke test; installs terraform and runs terraform validate
