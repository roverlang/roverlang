"""Replay each accepted byte sequence with fresh fixtures, without model access."""

import csv
import hashlib
import os
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parent
exe = (
    root.parents[1]
    / "target/release"
    / ("roverlang.exe" if os.name == "nt" else "roverlang")
)
accepted = root / "accepted"
with (root / "baseline.csv").open(newline="", encoding="utf-8") as file:
    rows = list(csv.DictReader(file))
expected = {r["candidate"]: r["sha256"] for r in rows if r["whole_pass"] == "True"}
assert set(expected) == {p.name for p in accepted.glob("*.lua")} and expected
for name, checksum in expected.items():
    assert hashlib.sha256((accepted / name).read_bytes()).hexdigest() == checksum, name

# Run controls first. A broken fixture should fail before attributing errors to a model.
scripts = sorted((root / "solutions").glob("*.lua")) + sorted(accepted.glob("*.lua"))
for source in scripts:
    task = source.stem.split("-")[0]
    print("Replaying", source.name, flush=True)
    subprocess.run(
        [
            sys.executable,
            root / "evaluate.py",
            "--rover",
            exe,
            "--task",
            task,
            "--candidate",
            source,
        ],
        timeout=55,
        check=True,
    )
print(
    "Replayed", len(scripts), "scripts including", len(expected), "accepted submissions"
)
