"""Replay each accepted byte sequence with fresh fixtures, without model access."""

from concurrent.futures import ThreadPoolExecutor
import csv
import hashlib
import os
from pathlib import Path
import subprocess
import sys

from cohort import scores as validate_rc4

root = Path(__file__).resolve().parent
exe = (
    root.parents[1]
    / "target/release"
    / ("roverlang.exe" if os.name == "nt" else "roverlang")
)


def submissions(folder, scores):
    """Treat a missing file, extra program or changed byte as a broken cohort."""
    with scores.open(newline="", encoding="utf-8") as file:
        rows = list(csv.DictReader(file))
    if scores.name == "rc4.csv":
        print("RC4 scores", validate_rc4(rows))
    passing = [r for r in rows if r["whole_pass"] == "True"]
    expected = {r["candidate"]: r["sha256"] for r in passing}
    assert expected and len(expected) == len(passing)
    assert set(expected) == {p.name for p in folder.glob("*.lua")}
    for name, checksum in expected.items():
        assert hashlib.sha256((folder / name).read_bytes()).hexdigest() == checksum, (
            name
        )
    return sorted(folder.glob("*.lua"))


# Run controls first. A broken fixture should fail before attributing errors to a model.
controls = sorted((root / "solutions").glob("*.lua"))
assert len(controls) == 10
accepted = submissions(root / "accepted", root / "baseline.csv")
accepted += submissions(root / "candidate", root / "candidate.csv")
# Keep each generation cohort identifiable even when two models emit
# identical source. Verify every digest before running its Lua file.
accepted += submissions(root / "rc3", root / "rc3.csv")
accepted += submissions(root / "rc4", root / "rc4.csv")
if len(sys.argv) == 2:
    exe = Path(sys.argv[1]).resolve(strict=True)
scripts = controls + accepted


def replay(source):
    task = source.stem.split("-")[0]
    print("Replaying", source.parent.name, source.name, flush=True)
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


# Each worker owns a disposable directory and dynamic loopback endpoint.
# Keep the six-second per-invocation budget intact even on small runners.
for source in controls:
    replay(source)
with ThreadPoolExecutor(3) as pool:
    list(pool.map(replay, accepted))
print(
    "Replayed", len(scripts), "scripts including", len(accepted), "accepted submissions"
)
