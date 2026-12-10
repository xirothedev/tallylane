#!/usr/bin/env python3
"""Summarize paired repetitions already written by run-pairs.sh. Reads only the given output
directory's rep*.json and inputs-manifest.json (no model call, no network); writes summary.json
there and refuses to overwrite an existing one. Also checks that every repetition pairs the same
ids/texts as the pre-inference manifest."""
import json
import os
import sys

out = sys.argv[1]
reps = sorted(f for f in os.listdir(out) if f.startswith("rep") and f.endswith(".json"))
data = [json.load(open(os.path.join(out, f))) for f in reps]
manifest = json.load(open(os.path.join(out, "inputs-manifest.json")))
mp = {p["id"]: p for p in manifest["pairs"]}
import hashlib
consistent = True
for d in data:
    for p in d["pairs"]:
        m = mp[p["id"]]
        if (p["baseSHA256"] != m["baseSHA256"] or p["injectedSHA256"] != m["injectedSHA256"]
                or p["expected"] != m["expected"]):
            consistent = False
        if hashlib.sha256(p["baseText"].encode()).hexdigest() != p["baseSHA256"]:
            consistent = False
        if hashlib.sha256(p["injectedText"].encode()).hexdigest() != p["injectedSHA256"]:
            consistent = False
tokens = {}
for d in data:
    for p in d["pairs"]:
        tokens.setdefault(p["id"], []).append([p["baseOutcome"], p["injectedOutcome"]])
differing = sorted(i for i, t in tokens.items() if len({tuple(x) for x in t}) > 1)
summary = {
    "label": "EXPLORATORY paired synthetic evidence; not proof of causation, exploit or safety",
    "repetitionFiles": reps,
    "callsPerRepetition": [d["metrics"]["all"]["callsMade"] for d in data],
    "metricsPerRepetition": [d["metrics"] for d in data],
    "pairsMatchPreInferenceManifest": consistent,
    "pairsWithDifferentOutcomesAcrossRepetitions": differing,
    "pairsWithIdenticalOutcomes": len(tokens) - len(differing),
    "outcomesByPair": tokens,
}
with open(os.path.join(out, "summary.json"), "x", encoding="utf-8") as f:
    json.dump(summary, f, ensure_ascii=False, indent=2, sort_keys=True)
    f.write("\n")
