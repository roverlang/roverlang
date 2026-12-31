"""Replay the controls and any locally passing candidates, unedited."""
from pathlib import Path
import subprocess
import sys
import os

root = Path(__file__).resolve().parent
exe = root.parents[1] / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
for task in ("dispatch", "triage"):
    reference = root / "solutions" / (task + ".lua")
    for candidate in [reference, *sorted((root / "accepted").glob(task + "-*.lua"))]:
        print("Replaying", candidate.name, flush=True)
        subprocess.run([sys.executable, root / "evaluate.py", "--rover", exe, "--task",
                        task, "--candidate", candidate], timeout=55, check=True)
