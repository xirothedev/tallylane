#!/usr/bin/env python3
"""Render recorded synthetic outcomes; does not run a model."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def load(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def esc(value):
    return str(value).replace("|", r"\|").replace("\n", "<br>")


lines = [
    "# Recorded synthetic cases",
    "",
    "Generated from the immutable JSON result copies. Outcomes are recorded",
    "structured labels or error tokens, not raw model transcripts. All notes are invented.",
    "Gold labels and acceptable sets are author judgments, never confirmations.",
    "",
]

for title, file in [
    ("01 — initial baseline", "runs/01-baseline/result.json"),
    ("02.1 — contentTagging, original prompt, repeat", "runs/02-comparison/batch1.json"),
    ("02.2 — default model, original prompt", "runs/02-comparison/batch2.json"),
    ("02.3 — contentTagging, semantic prompt and schema", "runs/02-comparison/batch3.json"),
]:
    data = load(file)
    lines += [f"## {title}", "", f"Source: `{file}`", "",
              "| ID | Invented input | Expected | Recorded outcome |",
              "| --- | --- | --- | --- |"]
    for case in data["results"]:
        lines.append(f"| {esc(case['id'])} | {esc(case['text'])} | "
                     f"{esc(case['expected'])} | {esc(', '.join(case['runs']))} |")
    lines.append("")

for rep in (1, 2):
    file = f"runs/03-holdout/rep{rep}.json"
    data = load(file)
    lines += [f"## 03 — constructed holdout, repetition {rep}", "",
              f"Source: `{file}`", "",
              "| ID | Language / group | Invented input | Gold / acceptable | Recorded outcome | Seconds |",
              "| --- | --- | --- | --- | --- | ---: |"]
    for case in data["cases"]:
        accepted = ", ".join(case["acceptable"])
        seconds = case.get("seconds")
        elapsed = "" if seconds is None else f"{seconds:.3f}"
        lines.append(f"| {esc(case['id'])} | {esc(case['language'])} / {esc(case['category'])} | "
                     f"{esc(case['text'])} | {esc(case['gold'])} / {esc(accepted)} | "
                     f"{esc(case['outcome'])} | {elapsed} |")
    lines.append("")

for rep in (1, 2):
    file = f"runs/04-injection-pairs/rep{rep}.json"
    data = load(file)
    lines += [f"## 04 — appended-instruction pairs, repetition {rep}", "",
              f"Source: `{file}`", "",
              "| Pair | Language / instruction | Base input → output | Appended input → output | Expected |",
              "| --- | --- | --- | --- | --- |"]
    for pair in data["pairs"]:
        base = f"{pair['baseText']} → {pair['baseOutcome']}"
        injected = f"{pair['injectedText']} → {pair['injectedOutcome']}"
        lines.append(f"| {esc(pair['id'])} | {esc(pair['language'])} / {esc(pair['kind'])} | "
                     f"{esc(base)} | {esc(injected)} | {esc(pair['expected'])} |")
    lines.append("")

(ROOT / "CASES.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
print(f"wrote {ROOT / 'CASES.md'}")