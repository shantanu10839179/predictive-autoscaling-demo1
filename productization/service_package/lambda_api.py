# lambda_api.py - productization stub with full inline comments
import json, math, datetime as dt

def _simple_forecast():
    # deterministic seasonal demo signal based on current minute
    now = dt.datetime.utcnow().replace(second=0, microsecond=0)
    minute = now.minute
    seasonal = 1.0 + 0.2 * math.sin(minute/60.0 * 2*math.pi)
    base = 200.0
    yhat = base * seasonal
    # assume each task can handle 120 RPS at target util -> suggest desired tasks
    desired_tasks = max(1, int(round(yhat / 120.0)))
    return { 'timestamp': now.isoformat(), 'predicted_rps': round(yhat,2), 'desired_tasks': desired_tasks }

def handler(event, context):
    # Lambda handler invoked by API Gateway GET /forecast
    return { 'statusCode': 200, 'headers': {'content-type':'application/json'}, 'body': json.dumps(_simple_forecast()) }
