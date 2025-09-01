"""explain_writer.py
Persist explain payloads (predictor internals + planner internals) as JSON for walkthroughs.
"""
import json
from typing import Dict, Any

def write_explain(path: str, payload: Dict[str, Any]):
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(payload, f, indent=2)
