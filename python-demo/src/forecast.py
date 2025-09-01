"""forecast.py
Predictor and capacity planner with detailed inline notes.

Functions:
- simple_exponential_smoothing(values, alpha): smooths history to produce base level
- build_daily_indices(history): builds minute-of-day seasonal multipliers
- predict_next(history, horizon_steps, alpha): returns future predictions + explain dict
- plan_capacity(predictions, rps_per_task, target_utilization, headroom_pct, min_tasks, max_tasks): converts RPS -> tasks
"""

from typing import List, Tuple, Dict, Any
import statistics, math, datetime as dt

def simple_exponential_smoothing(values: List[float], alpha: float = 0.3) -> List[float]:
    """Return smoothed level series for the input values.
    - alpha: smoothing factor (0 < alpha <= 1). Lower alpha -> smoother series.
    """
    if not values:
        return []
    level = values[0]  # initialize level to first observation
    out = [level]
    for x in values[1:]:
        # Update equation: level_t = alpha * x_t + (1-alpha) * level_{t-1}
        level = alpha * x + (1.0 - alpha) * level
        out.append(level)
    return out

def build_daily_indices(history: List[Tuple[dt.datetime, float]]) -> Dict[int, float]:
    """Compute multiplicative seasonal indices keyed by minute-of-day (0..1439).
    Each index is (average_at_minute / global_average). We use this to modulate base_level.
    """
    buckets = {}
    vals = []
    for ts, rps in history:
        mod = ts.hour * 60 + ts.minute
        buckets.setdefault(mod, []).append(rps)
        vals.append(rps)
    global_avg = statistics.mean(vals) if vals else 1.0
    indices = {}
    for mod, arr in buckets.items():
        # index >1 means this minute-of-day tends to be above average
        indices[mod] = (statistics.mean(arr) / global_avg) if global_avg > 0 else 1.0
    return indices

def predict_next(history: List[Tuple[dt.datetime, float]], horizon_steps: int = 12, alpha: float = 0.3) -> Tuple[List[Tuple[dt.datetime, float]], Dict[str, Any]]:
    """Main forecasting API.
    - history: recent observations [(ts, rps), ...]
    - horizon_steps: number of future steps (e.g., 12 -> 1 hour @ 5-minute samples)
    - alpha: SES smoothing factor
    Returns (predictions, explain_payload)
    """
    explain: Dict[str, Any] = {'alpha': alpha, 'horizon_steps': horizon_steps}

    if len(history) < 6:
        # safety: require a minimum number of samples for a stable forecast
        raise ValueError('need at least 6 points of history for a sensible forecast')

    # Build seasonal profile and record a small sample for the explain payload
    indices = build_daily_indices(history)
    explain['indices_sample'] = dict(list(indices.items())[:5])

    # Extract numeric values and smooth them
    values = [r for _, r in history]
    smoothed = simple_exponential_smoothing(values, alpha=alpha)
    explain['smoothed_tail'] = smoothed[-5:] if len(smoothed) >= 5 else smoothed

    # The last smoothed level is used as the base forecast level
    base_level = smoothed[-1]
    explain['base_level'] = base_level

    # Compute the time delta between samples (assumes regular sampling)
    step = history[-1][0] - history[-2][0]
    last_ts = history[-1][0]

    predictions: List[Tuple[dt.datetime, float]] = []
    for i in range(1, horizon_steps + 1):
        ts = last_ts + step * i
        mod = ts.hour * 60 + ts.minute
        seasonal = indices.get(mod, 1.0)
        yhat = max(0.0, base_level * seasonal)
        predictions.append((ts, yhat))

    explain['predictions_head'] = [(p[0].isoformat(), p[1]) for p in predictions[:3]]
    return predictions, explain

def plan_capacity(predictions: List[Tuple[dt.datetime, float]], rps_per_task: float = 120.0, target_utilization: float = 0.6, headroom_pct: float = 15.0, min_tasks: int = 1, max_tasks: int = 50) -> Dict[str, Any]:
    """Convert predicted RPS into desired task count with guardrails.
    - rps_per_task: maximum sustainable rps at 100% utilization per task
    - target_utilization: fraction we aim to use (e.g., 0.6)
    - headroom_pct: extra margin to absorb unexpected surges
    Returns a dict with 'desired_tasks' and 'explain' payload.
    """
    explain = {
        'rps_per_task': rps_per_task,
        'target_utilization': target_utilization,
        'headroom_pct': headroom_pct,
        'min_tasks': min_tasks,
        'max_tasks': max_tasks
    }

    # Conservative approach: use peak predicted RPS within horizon
    peak = max((r for _, r in predictions), default=0.0)
    explain['peak_rps'] = peak

    effective_capacity = rps_per_task * target_utilization
    explain['effective_capacity'] = effective_capacity

    raw = math.ceil(peak / effective_capacity) if effective_capacity > 0 else 0
    explain['raw_needed'] = raw

    # Apply headroom percentage
    with_headroom = math.ceil(raw * (1.0 + headroom_pct / 100.0))
    explain['with_headroom'] = with_headroom

    # Bound between min and max
    bounded = max(min_tasks, min(max_tasks, with_headroom))
    explain['bounded'] = bounded

    return {'desired_tasks': int(bounded), 'explain': explain}
