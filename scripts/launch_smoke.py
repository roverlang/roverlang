"""Exercise the public README against an existing release binary, entirely offline."""
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")


def invoke(*args, expected=0, data=None):
    """Keep the caller's environment out of the examples, including search paths."""
    env = {"PATH": ""}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]
    result = subprocess.run(
        [BIN, *args], input=data, capture_output=True, timeout=15, cwd=ROOT, env=env
    )
    if result.returncode != expected:
        raise RuntimeError(f"Unexpected exit status {result.returncode} for {args[0]}")
    return result.stdout


def verify():
    hello = "examples/hello.lua"
    invoke("check", hello)
    if invoke("run", hello).strip() != b"Hello from Roverlang!":
        raise ValueError("README greeting differs")
    if b"fs.read" not in invoke("guide"):
        raise ValueError("Missing discovery example")
    if json.loads(invoke("api", "fs.read", "--json"))["name"] != "fs.read":
        raise ValueError("Unexpected descriptor")
    request = ("call", "fs.read", "--json", json.dumps({"path": hello}))
    # The catalog filter alone must not grant access to the examples directory.
    denied = json.loads(invoke("--allow-op=fs.read", *request, expected=1))
    if denied["error"]["code"] != "PERMISSION_DENIED":
        raise ValueError("Expected read denial")
    granted = json.loads(invoke("--allow-op=fs.read", "--allow-read=examples", *request))
    if granted != {"success": True, "result": (ROOT / hello).read_bytes().decode()}:
        raise ValueError("Granted call must return the exact file")
    workflow = json.loads(invoke("run", "examples/workflow.lua", "--input-json", "-",
                                 "--", "staging", data=b'{"count":3}'))
    if workflow != {"success": True, "result": {"count": 3, "target": "staging"}}:
        raise ValueError("Unexpected workflow result")
    print("Launch examples passed, including denial without a read grant")


if __name__ == "__main__":
    verify()
