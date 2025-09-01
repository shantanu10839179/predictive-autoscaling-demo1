# Phase 1 — Python Demo (Predictor Prototype)

This local demo generates synthetic traffic, runs a simple predictor, and produces
an explain.json + forecast plot so reviewers can inspect exact variables and decisions.

Run:
```
pip install -r requirements.txt
python3 scripts/run_demo.py
```

Outputs:
- out/explain.json  # predictor internals + planner internals
- out/forecast.png  # plot of last 24h and 60m forecast
- out/scaling_plan.json  # desired task counts for forecast horizon
