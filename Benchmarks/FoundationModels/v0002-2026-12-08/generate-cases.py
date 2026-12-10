#!/usr/bin/env python3
"""Render the 64 recorded synthetic case outcomes without model calls."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
RUN = ROOT / "runs" / "classification-v2"


def esc(value):
    return str(value).replace("|", r"\|").replace("\n", "<br>")


lines = [
    "# Recorded synthetic inputs and outputs",
    "",
    "The notes and labels are invented. Raw structured content below is the",
    "recorded generated structure, not a full model transcript or token stream.",
    "Gold and acceptable sets are author judgments and were not sent to the model.",
    "",
]

for name in ("baseline-rep1", "v2-rep1", "baseline-rep2", "v2-rep2"):
    path = RUN / f"{name}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    lines += [
        f"## {name}", "", f"Source: `runs/classification-v2/{name}.json`", "",
        "| ID | Language / category | Invented input | Gold / acceptable | Outcome | Raw structured content | Seconds |",
        "| --- | --- | --- | --- | --- | --- | ---: |",
    ]
    for case in data["cases"]:
        seconds = case.get("seconds")
        elapsed = "" if seconds is None else f"{seconds:.3f}"
        lines.append(
            f"| {esc(case['id'])} | {esc(case['language'])} / {esc(case['category'])} | "
            f"{esc(case['text'])} | {esc(case['gold'])} / {esc(', '.join(case['acceptable']))} | "
            f"{esc(case['outcome'])} | {esc(case.get('rawContent', ''))} | {elapsed} |"
        )
    lines.append("")

(ROOT / "CASES.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
print(f"wrote {ROOT / 'CASES.md'}")