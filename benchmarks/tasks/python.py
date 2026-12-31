"""Fixed Python implementation for the first five RoverBench fixtures."""
import json
import os
from pathlib import Path
import subprocess

task = os.environ["BENCH_TASK"]
if task in ("read", "missing"):
    data = Path("input/hello world.txt").read_bytes()
elif task == "json":
    value = json.loads(Path("input/config.json").read_bytes())
    value["build"] = 7
    data = json.dumps(value).encode()
elif task == "inventory":
    data = "".join(name + "\n" for name in sorted(os.listdir("input"))).encode()
elif task == "child":
    child = subprocess.run([os.environ["BENCH_PY"], "-I", "-S", "input/child.py",
                            "two words", "$(literal)"], capture_output=True)
    data = str(child.returncode).encode() + b":" + child.stderr
Path("out").write_bytes(data)
