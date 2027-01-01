from pathlib import Path
import json, sys, subprocess

exe = sys.argv[1]
for script in sorted(Path("trials").glob("*/*/a" + sys.argv[2] + ".lua")):
    report = script.with_suffix(".json")
    if report.exists():
        continue
    task = script.parent.name.split("-")[0]
    p = subprocess.run(
        [
            sys.executable,
            Path(__file__).with_name("evaluate.py"),
            "--rover",
            exe,
            "--task",
            task,
            "--candidate",
            script,
            "--report",
            report,
            "--label",
            "codex-" + str(script),
        ],
        capture_output=True,
        timeout=60,
    )
    if not report.exists():
        raise RuntimeError(p.stderr)
    d = json.loads(report.read_text())
    print(script, d["passed"], len(d["cases"]), d["false_successes"], flush=True)
