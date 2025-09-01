"""scripts/run_demo.py
Orchestrates the local demo:
1. generate_series() -> full history
2. pick a recent window -> predict_next()
3. plan_capacity() -> desired tasks
4. write out explain.json + forecast plot
"""
from pathlib import Path
import datetime as dt, json
import pandas as pd
from src.generator import generate_series
from src.forecast import predict_next, plan_capacity
from src.explain_writer import write_explain
import matplotlib.pyplot as plt

OUT = Path('out'); OUT.mkdir(exist_ok=True)
end = dt.datetime.now().replace(second=0, microsecond=0)
periods = 14 * 24 * 12  # 14 days of 5-minute samples
start = end - dt.timedelta(minutes=5 * periods)
history = generate_series(start, periods, step_minutes=5)

# Use the last 6 hours as the history window for the predictor (configurable)
window = history[-12*6:]  # 12 samples/hour * 6 hours

preds, pred_explain = predict_next(window, horizon_steps=12, alpha=0.3)
plan = plan_capacity(preds, rps_per_task=120.0, target_utilization=0.6, headroom_pct=15.0)

# Merge explain and write to disk for reviewers
explain_payload = {'predictor': pred_explain, 'planner': plan['explain'], 'decision': {'desired_tasks': plan['desired_tasks']}}
write_explain(str(OUT / 'explain.json'), explain_payload)

# Save a simple plot for visual review
ts = pd.DataFrame(history[-288:], columns=['ts','rps']).set_index('ts')  # last 24h
future_index = [preds[i][0] for i in range(len(preds))]
future_vals = [preds[i][1] for i in range(len(preds))]
plt.figure(figsize=(10,4))
plt.plot(ts.index, ts['rps'], label='history')
plt.plot(future_index, future_vals, label='forecast', linestyle='--')
plt.legend(); plt.title('RPS (last 24h) + 60m forecast'); plt.tight_layout()
plt.savefig(OUT / 'forecast.png')

with open(OUT / 'scaling_plan.json', 'w') as f:
    json.dump({'predicted_rps':[p[1] for p in preds], 'desired_tasks':[plan['desired_tasks']]}, f, indent=2)

print('Demo outputs written to out/')
