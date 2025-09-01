"""generator.py
Synthetic traffic time-series generator with line-by-line explanations.
Each line below documents what variables hold and why code runs.
"""

import math
import random
import datetime as dt
from typing import List, Tuple

# Main function used by scripts/run_demo.py
def generate_series(start: dt.datetime, periods: int, step_minutes: int = 5, base_rps: float = 180.0, noise_sigma: float = 6.0) -> List[Tuple[dt.datetime, float]]:
    """Produce a time series of (timestamp, rps).
    - start: beginning datetime for the series
    - periods: number of records to generate
    - step_minutes: spacing between samples (5 = 5 minutes)
    - base_rps: baseline requests per second (acts as scale)
    - noise_sigma: standard deviation for Gaussian noise
    Returns list of tuples (timestamp, observed_rps)
    """
    out: List[Tuple[dt.datetime, float]] = []  # final list to be returned
    for i in range(periods):
        # compute timestamp for this sample index
        t = start + dt.timedelta(minutes=step_minutes * i)

        # minute-of-day used for seasonal pattern
        minutes = t.hour * 60 + t.minute

        # daily seasonality: sinusoidal pattern across 24h
        # daily factor ranges roughly between 0.6 and 1.4
        daily = 1.0 + 0.4 * math.sin(2 * math.pi * (minutes) / 1440.0)

        # weekly seasonality: weekends slightly lower traffic
        weekday = t.weekday()  # 0 = Monday, 6 = Sunday
        weekly = 0.9 if weekday >= 5 else 1.0

        # slight trend: 1% growth per day (demonstration only)
        days_since_start = (t - start).total_seconds() / 86400.0
        trend = (1.0 + 0.01) ** days_since_start

        # expected value before noise: base * seasonality * trend
        expected = base_rps * daily * weekly * trend

        # observed value with small gaussian noise for realism
        noise = random.gauss(0.0, noise_sigma)
        observed = max(0.0, expected + noise)

        # append the timestamp and observed rps
        out.append((t, observed))

    return out
