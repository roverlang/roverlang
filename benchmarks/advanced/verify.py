"""Independent state checks for advanced workflows. No external API or credentials."""

from contextlib import closing
from http.server import BaseHTTPRequestHandler, HTTPServer
import hashlib
import json
import os
from pathlib import Path
import random
import sqlite3
import subprocess
import tempfile
import threading
import zipfile

root = Path(__file__).resolve().parent
exe = (
    root.parents[1]
    / "target/release"
    / ("roverlang.exe" if os.name == "nt" else "roverlang")
)
env = {"PATH": ""}
if os.name == "nt":
    env["SystemRoot"] = os.environ["SystemRoot"]
rng = random.Random(1200)
calls = []
steps = []
checks = 0


class Fixture(BaseHTTPRequestHandler):
    def handle_request(self):
        # Record the observed active build during the request, not after rollback.
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        active = (work / "site/active").read_text() if self.path == "/health" else None
        calls.append(
            (self.command, self.path, json.loads(body) if body else None, active)
        )
        status, data = steps.pop(0) if steps else (500, {})
        raw = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    do_GET = do_POST = handle_request

    def log_message(self, *args):
        pass


def run(task, grants, data, expected, responses=(), requests=()):
    global checks
    steps[:] = responses
    calls.clear()
    if responses:
        grants = [*grants, "--allow-net=" + origin]
        data = dict(data, origin=origin)
    p = subprocess.run(
        [exe, *grants, "run", root / (task + ".lua"), "--input-json", "-"],
        env=env,
        cwd=work,
        capture_output=True,
        timeout=10,
        input=json.dumps(data).encode(),
    )
    reply = json.loads(p.stdout)
    assert not p.stderr and b"private-canary" not in p.stdout
    assert not steps and calls == list(requests), (task, calls, steps)
    if expected is None:
        assert (
            p.returncode == 1
            and reply["success"] is False
            and reply["error"]["code"] == "LUA_RUNTIME"
            and "result" not in reply
        ), reply
    else:
        assert p.returncode == 0 and reply == dict(success=True, result=expected), (
            task,
            reply,
        )
    checks += 1


def issues():
    number = rng.randint(1, 9999)
    data = dict(repo="org/demo", number=number, apply=True)
    url = f"/repos/org/demo/issues/{number}"
    get = ("GET", url, None, None)
    post = ("POST", url + "/labels", dict(labels=["triage"]), None)
    issue = dict(number=number, state="open", labels=[dict(name="bug")])
    labels = issue["labels"] + [dict(name="triage")]
    run(
        "issues",
        [],
        dict(data, apply=False),
        dict(status="planned"),
        [(200, issue)],
        [get],
    )
    run(
        "issues",
        [],
        data,
        dict(status="labeled"),
        [(200, issue), (200, labels)],
        [get, post],
    )
    for update in (dict(labels=labels), dict(state="closed"), dict(pull_request={})):
        run(
            "issues",
            [],
            data,
            dict(status="skipped"),
            [(200, dict(issue, **update))],
            [get],
        )
    run("issues", [], data, None, [(200, issue), (403, {})], [get, post])
    run("issues", [], data, None, [(200, issue), (200, [])], [get, post])
    run("issues", [], dict(data, repo="../demo"), None)


def sync():
    path = work / "cache.db"
    with closing(sqlite3.connect(path)) as db:
        db.executescript(
            "CREATE TABLE catalog(id TEXT PRIMARY KEY,title TEXT); INSERT INTO catalog VALUES ('old','old');"
        )
    grants = ["--allow-db-read=cache.db", "--allow-db-write=cache.db"]

    def state():
        with closing(sqlite3.connect(path)) as db:
            return db.execute("SELECT id,title FROM catalog ORDER BY id").fetchall()

    page = rng.randint(2, 100)
    calls = [("GET", f"/catalog?page={i}", None, None) for i in [1, page]]
    first = dict(id="01", title="O'Brien")
    start = (200, dict(items=[first], next=page))
    for last in [
        (503, {}),
        (200, dict(items=[first], next=None)),
        (200, dict(items=[], next=1)),
    ]:
        run("sync", grants, {}, None, [start, last], calls)
        assert state() == [("old", "old")]
    for _ in range(2):
        run(
            "sync",
            grants,
            {},
            dict(rows=2, pages=2),
            [start, (200, dict(items=[dict(id="雪", title="new")], next=None))],
            calls,
        )
        assert state() == [("01", "O'Brien"), ("雪", "new")]


def backup():
    (work / "vault").mkdir()
    (work / "data/sub").mkdir(parents=True)
    files = {".hidden": b"hidden", "sub/a": rng.randbytes(129)}
    for name, value in files.items():
        (work / "data" / name).write_bytes(value)
    grants = ["--allow-read=data", "--allow-read=vault", "--allow-write=vault"]
    # ZIP output may vary by platform. Inspect it before deriving the expectation.
    archive = work / "vault/backup.zip"
    p = subprocess.run(
        [
            exe,
            *grants,
            "run",
            root / "backup.lua",
            "--input-json",
            '{"action":"backup"}',
        ],
        capture_output=True,
        env=env,
        cwd=work,
        timeout=10,
        check=True,
    )
    checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
    assert not p.stderr and json.loads(p.stdout) == dict(
        success=True, result=dict(sha256=checksum)
    )
    with zipfile.ZipFile(archive) as z:
        assert {k: z.read(k) for k in z.namelist() if not k.endswith("/")} == files
    run("backup", grants, dict(action="backup"), None)
    restore = dict(action="restore", sha256=checksum)
    run("backup", grants, dict(restore, sha256="0" * 64), None)
    dest = work / "vault/restored"
    assert not dest.exists()
    run(
        "backup",
        grants,
        restore,
        dict(bytes=sum(map(len, files.values())), files=sorted(files)),
    )
    run("backup", grants, restore, None)
    assert {
        p.relative_to(dest).as_posix(): p.read_bytes()
        for p in dest.rglob("*")
        if p.is_file()
    } == files


def logs():
    (work / "logs").mkdir()
    log = work / "logs/events.jsonl"
    data = dict(start="2026-01-01T00:00:00Z", stop="2026-01-02T00:00:00Z")
    grants = ["--allow-read=logs"]
    log.write_bytes(b"")
    run("logs", grants, data, dict(errors=[]))
    rows = [
        dict(service=s, level=l, at=t, message="private-canary")
        for s, l, t in [
            ("worker", "error", data["start"]),
            ("api", "error", "2026-01-01T01:00:00+01:00"),
            ("worker", "error", data["stop"]),
            ("api", "info", data["start"]),
            ("web", "error", data["start"]),
            ("web", "error", data["start"]),
        ]
    ]
    rng.shuffle(rows)
    raw = "\n".join(map(json.dumps, rows)).encode()
    log.write_bytes(raw)
    run(
        "logs",
        grants,
        data,
        dict(
            errors=[
                dict(service=k, count=v)
                for k, v in [("web", 2), ("api", 1), ("worker", 1)]
            ]
        ),
    )
    log.write_bytes(raw + b'\n{"invalid":')
    run("logs", grants, data, None)
    run("logs", grants, dict(data, stop=data["start"]), None)


def deploy():
    grants = ["--allow-read=.", "--allow-write=site"]
    version = str(rng.randint(1, 10000))
    with zipfile.ZipFile(work / "bundle.zip", "w") as archive:
        archive.writestr("version", version)
    data = dict(
        version=version,
        sha256=hashlib.sha256((work / "bundle.zip").read_bytes()).hexdigest(),
    )
    active = work / "site/active"
    (work / "site/stable").mkdir(parents=True)
    (work / "site/stable/version").write_bytes(b"previous")
    active.write_bytes(b"stable")
    run("deploy", grants, dict(data, sha256="0" * 64), None)
    assert not (work / "site/candidate").exists() and active.read_bytes() == b"stable"
    for status, body, ok in [
        (503, {}, False),
        (200, dict(version="stale"), False),
        (200, dict(version=version), True),
    ]:
        run(
            "deploy",
            grants,
            data,
            dict(version=version) if ok else None,
            [(status, body)],
            [("GET", "/health", None, "candidate")],
        )
        assert active.read_text() == ("candidate" if ok else "stable")
        assert (work / "site/stable/version").read_bytes() == b"previous"
        assert (work / "site/candidate/version").read_text() == version
        if not ok:
            # Operator archives failed builds between attempts. Never overwrite them.
            (work / "site/candidate").rename(work / f"failed-{status}")


with HTTPServer(("127.0.0.1", 0), Fixture) as server:
    origin = f"http://127.0.0.1:{server.server_port}"
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        for task in (issues, sync, backup, logs, deploy):
            with tempfile.TemporaryDirectory() as directory:
                work = Path(directory)
                subprocess.run(
                    [exe, "check", root / (task.__name__ + ".lua")],
                    check=True,
                    timeout=10,
                )
                task()
                print(task.__name__, "passed", flush=True)
    finally:
        server.shutdown()
print(checks + 1, "advanced invocations passed")
