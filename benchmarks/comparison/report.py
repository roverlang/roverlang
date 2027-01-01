"""Reduce whole-workflow outcomes and model usage without exporting prompts."""

import csv
import hashlib
import json
from pathlib import Path
import statistics
import sys
from generate import LANG, TASKS

folder = Path(sys.argv[1])
scores = json.loads((folder / "scores.json").read_text())
rows = []
for name, score in sorted(scores.items()):
    path = folder / name
    model, task, lang, attempt = path.stem.rsplit("-", 3)
    if hashlib.sha256(path.read_bytes()).hexdigest() != score["sha256"]:
        raise ValueError(f"Unscored changes in {name}")
    meta = json.loads(path.with_suffix(".json").read_text())
    (usage,) = meta["usage"]
    rows.append(
        dict(
            model=model,
            task=task,
            language=lang,
            attempt=int(attempt),
            passed=not score["errors"],
            cases=len(score["ms"]),
            errors=json.dumps(score["errors"], sort_keys=True),
            false_successes=score["false_successes"],
            seconds=meta["seconds"],
            input_tokens=usage["input_tokens"],
            output_tokens=usage["output_tokens"],
            sha256=score["sha256"],
            milliseconds=json.dumps(score["ms"]),
        )
    )
for lang in LANG:
    group = [r for r in rows if r["language"] == lang]
    first = [r for r in group if r["attempt"] == 1]
    expected = {(m, t) for t in TASKS for m in ["gpt-6-luna", "gpt-6.2-sol"]}
    if {(r["model"], r["task"]) for r in first} != expected:
        raise ValueError("Incomplete first round")
    needed = {(r["model"], r["task"]) for r in first if not r["passed"]}
    if {(r["model"], r["task"]) for r in group if r["attempt"] == 2} != needed:
        raise ValueError("Incomplete repair round")
    times = [ms for r in group if r["passed"] for ms in json.loads(r["milliseconds"])]
    print(
        lang,
        "first",
        sum(r["passed"] for r in first),
        "repairs",
        len(needed),
        "final",
        sum(r["passed"] for r in group),
        "false successes",
        sum(r["false_successes"] for r in group),
        "input",
        sum(r["input_tokens"] for r in group),
        "output",
        sum(r["output_tokens"] for r in group),
        "median passing case ms",
        statistics.median(times) if times else None,
    )
with (folder / "attempts.csv").open("w", newline="") as stream:
    writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
