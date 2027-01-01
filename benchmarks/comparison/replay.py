"""Replay only reviewed Roverlang sources with the minimal input grant."""

import csv
import hashlib
import os
from pathlib import Path
import sys

from grade import grade

root = Path(__file__).resolve().parent
exe = (
    root.parents[1]
    / "target/release"
    / ("roverlang.exe" if os.name == "nt" else "roverlang")
)
if len(sys.argv) > 1:
    exe = Path(sys.argv[1]).resolve(strict=True)
with (root / "attempts.csv").open(newline="", encoding="utf-8") as stream:
    accepted = {
        f"{r['model']}-{r['task']}-lua-{r['attempt']}.lua": r
        for r in csv.DictReader(stream)
        if r["language"] == "lua" and r["passed"] == "True"
    }
files = list((root / "accepted").glob("*.lua"))
if len(accepted) != 6 or set(accepted) != {p.name for p in files}:
    raise ValueError("Incomplete comparison cohort")
count = 0
for path in files:
    row = accepted[path.name]
    if hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]:
        raise ValueError(f"Unreviewed source {path.name}")
    result = grade(path, row["task"], [exe, "--allow-read=input", "run"])
    if result["errors"] or len(result["ms"]) != int(row["cases"]):
        raise ValueError((path.name, result))
    count += len(result["ms"])
print(len(files), "reviewed scripts passed", count, "cases")
