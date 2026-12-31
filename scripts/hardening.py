"""Exercise the release candidate with disposable data and bounded subprocesses.

Run the exact binary a user would deploy. Timeouts keep a broken VM hook from
hanging CI. Synthetic canaries make accidental disclosure a test failure.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
SECRET = "synthetic-private-marker"


def run(root, *args, status=0):
    proc = subprocess.run([BIN, *args], cwd=root, capture_output=True, timeout=15,
                          env=dict(os.environ, ROVER_CANARY=SECRET))
    assert proc.returncode == status, (proc.returncode, proc.stderr[:256], proc.stdout[:256])
    assert SECRET.encode() not in proc.stderr
    return proc


def budgets(root):
    for script in (
        "while true do end",
        "coroutine.resume(coroutine.create(function() while true do end end))",
        "pcall(function() while true do end end); fs.write('late','bad')",
        "print(string.rep('x',70*1024*1024))",
        "print(string.rep('x',8*1024*1024))",
        "for i=1,10001 do system.os() end",
        "local x='a'; for i=1,30 do x={x,x} end; json.encode(x)",
        "local x=string.rep('x',6*1024*1024); json.encode({x,x,x})",
    ):
        result = run(root, "--allow-write=.", "eval", script, status=1)
        assert not result.stdout and b"LIMIT_EXCEEDED" in result.stderr, result.stderr[:256]
    assert not (root / "late").exists()
    source = root / "large.lua"
    source.write_bytes(b"fs.write('late','bad')\n--" + b"x" * (8 * 1024 * 1024))
    for action in ("run", "check"):
        result = run(root, "--allow-write=.", action, source.name, status=1)
        assert b"LIMIT_EXCEEDED" in result.stderr and not (root / "late").exists()
    source.unlink()
    assert run(root, "eval", "print('a',nil,true,2)").stdout == b"a\tnil\ttrue\t2\n"


def audit(root):
    def events(proc):
        return [json.loads(line) for line in proc.stderr.splitlines()]

    raw = run(root, "--audit", "--allow-env=ROVER_CANARY", "call", "env.get",
              "--json", '{"name":"ROVER_CANARY"}')
    assert json.loads(raw.stdout)["result"] == SECRET
    event, = events(raw)
    assert event["operation"] == "env.get" and event["status"] == "OK"
    assert b"ROVER_CANARY" not in raw.stderr
    # Paths and error text are caller data too. Denied and malformed inputs
    # must not reach audit logs even if the script raises a custom error.
    failed = run(root, "--audit", "eval",
                 f"pcall(fs.read,'{SECRET}'); error('{SECRET}')", status=1)
    assert [e["status"] for e in events(failed)] == ["PERMISSION_DENIED", "LUA_RUNTIME"]
    for tool, args, expected in [
        ("time.format", {"milliseconds": SECRET}, "INVALID_ARGUMENT"),
        ("fs.read", {SECRET: 0}, "INVALID_ARGUMENT"),
        ("http.request", {"url": "https://example.org/?" + SECRET,
                          "options": {"headers": {"Authorization": SECRET}}}, "PERMISSION_DENIED"),
        ("sqlite.query", {"path": "absent.db", "sql": "SELECT '" + SECRET + "'"}, "PERMISSION_DENIED"),
        ("process.run", {"program": str(BIN), "options": {
            "args": ["eval", f"print('{SECRET}')"], "stream": True}}, "INVALID_ARGUMENT"),
    ]:
        result = run(root, "--audit", f"--allow-exec={BIN}", "call", tool, "--json",
                     json.dumps(args), status=1)
        assert SECRET.encode() not in result.stdout
        assert json.loads(result.stdout)["error"]["code"] == expected, result.stdout
        event, = events(result)
        assert event["operation"] == tool and event["status"] == expected


def previews(root):
    (root / "original").write_bytes(b"original")
    grants = ["--allow-read=.", "--allow-write=.", "--allow-delete=."]

    def snapshot():
        return {p.name: p.read_bytes() for p in root.iterdir()}

    before = snapshot()
    for name, args, expected in [
        ("fs.write", {"path": "new", "text": SECRET}, None),
        ("fs.write", {"path": "original", "text": SECRET, "overwrite": True}, None),
        ("json.write", {"path": "new", "value": [SECRET]}, None),
        ("fs.copy", {"source": "original", "destination": "new"}, None),
        ("fs.move", {"source": "original", "destination": "new"}, None),
        ("fs.write", {"path": "original", "text": SECRET}, "FS_EXISTS"),
        ("fs.copy", {"source": "missing", "destination": "new"}, "FS_NOT_FOUND"),
        ("fs.move", {"source": "original", "destination": "../outside"}, "PERMISSION_DENIED"),
        ("fs.write", {"path": "new", "text": 1}, "INVALID_ARGUMENT"),
        ("fs.remove", {"path": "original"}, "PREVIEW_UNSUPPORTED"),
        ("process.run", {"program": str(BIN), "options": {}}, "PREVIEW_UNSUPPORTED"),
    ]:
        proc = run(root, *grants, "--audit", "--dry-run", "call", name, "--json",
                   json.dumps(args), status=int(expected is not None))
        assert SECRET.encode() not in proc.stdout
        response = json.loads(proc.stdout)
        event = json.loads(proc.stderr)
        assert event["dry_run"] and event["status"] == (expected or "OK"), event
        if expected:
            assert response["error"]["code"] == expected
        else:
            assert response["result"]["dry_run"] and response["result"]["operation"] == name
        assert snapshot() == before
    denied = run(root, "--dry-run", "call", "fs.write", "--json",
                 '{"path":"new","text":"x"}', status=1)
    assert json.loads(denied.stdout)["error"]["code"] == "PERMISSION_DENIED"
    run(root, *grants, "--dry-run", "eval", "fs.write('new','x')", status=2)
    assert snapshot() == before
    run(root, *grants, "call", "fs.write", "--json", '{"path":"new","text":"x"}')
    assert (root / "new").read_bytes() == b"x"


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        for check in (budgets, audit, previews):
            check(Path(work))
            print(check.__name__, "passed")
