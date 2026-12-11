#!/usr/bin/env python3
"""Summarize holdout repetitions already written by run-holdout.sh. Reads only the given
output directory's rep*.json (no model call, no network) and writes summary.json there,
refusing to overwrite an existing summary.json."""
import json
import os
import sys

out = sys.argv[1]
reps = sorted(f for f in os.listdir(out) if f.startswith("rep") and f.endswith(".json"))
data = [json.load(open(os.path.join(out, f))) for f in reps]
cases = {}
for d in data:
    for c in d["cases"]:
        cases.setdefault(c["id"], []).append(c["outcome"])
differing = sorted(i for i, o in cases.items() if len(set(o)) > 1)
summary = {
    "repetitionFiles": reps,
    "calls": [d["metrics"]["all"]["callsMade"] for d in data],
    "metricsPerRepetition": [d["metrics"] for d in data],
    "casesWithDifferentOutcomesAcrossRepetitions": differing,
    "casesWithIdenticalOutcomes": len(cases) - len(differing),
    "outcomesByCase": cases,
}
path = os.path.join(out, "summary.json")
with open(path, "x", encoding="utf-8") as f:
    json.dump(summary, f, ensure_ascii=False, indent=2, sort_keys=True)
    f.write("\n")
