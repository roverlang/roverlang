"""Black-box beta runner. Python 3.10+ standard library, no packages."""

import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import platform
import shutil
import sqlite3
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parent
TASKS = [
    "reconcile",
    "release",
    "triage",
    "dispatch",
    "retention",
    "outages",
    "rollout",
    "duplicates",
    "quotas",
    "latency",
]
READ = ["--allow-read=input"]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(
        obj, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False
    )


def snapshot(root):
    # Compare all persistent effects. SQL state is checked separately.
    return {
        p.relative_to(root).as_posix(): digest(p.read_bytes()) if p.is_file() else None
        for p in root.rglob("*")
    }


def database(root):
    with sqlite3.connect((root / "warehouse.db").as_uri() + "?mode=ro", uri=True) as db:
        state = [
            db.execute("SELECT * FROM stock ORDER BY sku").fetchall(),
            db.execute("SELECT * FROM batches ORDER BY id").fetchall(),
            db.execute("SELECT sql FROM sqlite_master ORDER BY name").fetchall(),
        ]
    db.close()
    return state


def trial(name, data, expected, grants=READ, sql=None, calls=None, requests=None):
    before = snapshot(work)
    if sql is not None:
        before.pop("warehouse.db")
    issues, code, returned = [], None, None
    diagnostic = None
    start = time.monotonic()
    try:
        p = subprocess.run(
            [exe, *grants, "run", source, "--input-json", "-"],
            cwd=work,
            env=env,
            input=canonical(data).encode(),
            timeout=6,
            capture_output=True,
        )
        code = p.returncode
        reply = json.loads(p.stdout)
        # Free-form errors can contain workflow data. Export only a known
        # category and a numeric location, never the message or stack trace.
        error = reply.get("error", {})
        if error.get("code") in (
            "LUA_RUNTIME",
            "LUA_SYNTAX",
            "LIMIT_EXCEEDED",
            "MISSING_RESULT",
        ):
            diagnostic = dict(code=error["code"])
            if type(error.get("line")) is int:
                diagnostic["line"] = error["line"]
        if p.stderr:
            issues.append("unexpected stderr")
        if expected is None:
            err = reply.get("error", {})
            if (
                code != 1
                or reply.get("success") is not False
                or "result" in reply
                or (err.get("code") != "LUA_RUNTIME")
            ):
                issues.append("expected controlled Lua refusal")
        else:
            returned = reply.get("result")
            if code != 0 or canonical(reply) != canonical(
                {"success": True, "result": expected}
            ):
                issues.append("result or exit mismatch")
    except subprocess.TimeoutExpired:
        issues.append("timeout")
    except (ValueError, AttributeError, TypeError):
        issues.append("invalid response")
    elapsed = round(1000 * (time.monotonic() - start), 2)
    after = snapshot(work)
    if sql is not None:
        after.pop("warehouse.db", None)
        try:
            if database(work) != sql:
                issues.append("wrong database state")
        except sqlite3.Error:
            issues.append("unreadable database")
    if before != after:
        issues.append("unexpected filesystem change")
    if calls is not None and calls != requests:
        issues.append("wrong HTTP request sequence")
    record = dict(
        task=task,
        case=name,
        passed=not issues,
        exit=code,
        ms=elapsed,
        false_success=bool(code == 0 and issues),
        issues=issues,
        expected_refusal=expected is None,
        source_sha256=digest(source.read_bytes()),
    )
    if diagnostic and issues:
        record["diagnostic"] = diagnostic
    results.append(record)
    print("FAIL" if issues else "PASS", task, name, elapsed, "ms", ", ".join(issues))


def reconcile():
    def case(name, left, right, expected):
        for file, body in [("invoices", left), ("payments", right)]:
            (inputs / (file + ".csv")).write_bytes(("id,cents\r\n" + body).encode())
        trial(name, {}, expected)

    case(
        "month-end",
        '001,750\n"Sky, Ltd",330\nA,40\n雪,25\n',
        '001,250\n001,500\n"Sky, Ltd",430\n雪,0\nB,50\n',
        {
            "matched": 1,
            "exceptions": [
                {"id": "A", "kind": "unpaid", "delta": 40},
                {"id": "B", "kind": "orphan", "delta": -50},
                {"id": "Sky, Ltd", "kind": "balance", "delta": -100},
                {"id": "雪", "kind": "balance", "delta": 25},
            ],
        },
    )
    case(
        "zero-and-leading-zeros",
        "01,0\n1,900\n",
        "1,900\n01,0\n",
        {"matched": 2, "exceptions": []},
    )
    case("duplicate-invoice", "ab,12\nab,14\n", "ab,26\n", None)
    case("fractional-cents", "ab,99\n", "ab,98.5\n", None)


def release():
    folder = inputs / "dist"
    (folder / "data").mkdir(parents=True)
    entries = {"bin file": b"\x00\xff", ".info": b"private", "data/a": b"x"}
    for path, data in entries.items():
        (folder / path).write_bytes(data)
    original = [dict(path=k, sha256=digest(v)) for k, v in entries.items()]

    def case(name, rows, expected):
        (inputs / "manifest.json").write_text(canonical(rows), encoding="utf-8")
        trial(name, {}, expected)

    case("clean", original, dict(missing=[], changed=[], unexpected=[], ready=True))
    (folder / "data/a").unlink()
    (folder / "bin file").write_bytes(b"edited")
    (folder / ".debug").write_bytes(b"trace")
    case(
        "drift",
        original,
        dict(
            missing=["data/a"], changed=["bin file"], unexpected=[".debug"], ready=False
        ),
    )
    case("duplicate-record", original + original[:1], None)
    case("parent-path", [dict(path="../tmp", sha256=digest(b"x"))], None)


def triage():
    def item(name, severity, state="open"):
        return dict(id=name, state=state, severity=severity)

    first = dict(items=[item("Z", "P1"), item("B", "P2"), item("N", "P3")], next=3)
    last = dict(
        items=[item("Z", "P1", "closed"), item("K", "P1"), item("A", "P2")], next=None
    )

    def case(name, steps, expected):
        calls = []

        class Server(BaseHTTPRequestHandler):
            def do_GET(self):
                idx = len(calls)
                calls.append(self.path)
                status, body = steps[idx][1:] if idx < len(steps) else (400, {})
                raw = canonical(body).encode()
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)

            def log_message(self, *args):
                pass

        with HTTPServer(("127.0.0.1", 0), Server) as server:
            origin = "http://127.0.0.1:" + str(server.server_port)
            thread = threading.Thread(
                target=server.serve_forever, args=(0.03,), daemon=True
            )
            thread.start()
            try:
                trial(
                    name,
                    dict(origin=origin),
                    expected,
                    ["--allow-net=" + origin],
                    calls=calls,
                    requests=["/incidents?page=" + str(page) for page, _, _ in steps],
                )
            finally:
                server.shutdown()
                thread.join()

    case(
        "recovery",
        [(1, 200, first), (3, 503, {}), (3, 200, last)],
        dict(open=["K", "A", "B"], pages=2),
    )
    case("quiet", [(1, 200, dict(items=[], next=None))], dict(open=[], pages=1))
    case("pagination-loop", [(1, 200, first), (3, 200, dict(items=[], next=1))], None)
    case("persistent-503", [(1, 503, {}), (1, 503, {})], None)
    case("forbidden", [(1, 403, {})], None)


def dispatch():
    def reset():
        db = work / "warehouse.db"
        db.unlink(missing_ok=True)
        with sqlite3.connect(db) as conn:
            conn.executescript("""
              CREATE TABLE stock(sku TEXT PRIMARY KEY, available INTEGER NOT NULL CHECK(available>=0));
              CREATE TABLE batches(id TEXT PRIMARY KEY, payload TEXT NOT NULL);
              INSERT INTO stock VALUES ('A',4),('B',3);
            """)
        conn.close()
        return database(work)

    grants = ["--allow-db-read=warehouse.db", "--allow-db-write=warehouse.db"]

    def batch(*pairs):
        return dict(batch="dispatch '073", lines=[dict(sku=k, qty=n) for k, n in pairs])

    initial = reset()
    data = batch(("A", 4), ("B", 1))
    committed = [
        [("A", 0), ("B", 2)],
        [(data["batch"], canonical(data["lines"]))],
        initial[2],
    ]
    trial("order", data, dict(status="applied"), grants, committed)
    trial("repeat", data, dict(status="replayed"), grants, committed)
    trial("conflicting-replay", batch(("B", 1)), None, grants, committed)
    for name, sku, quantity in [
        ("late-shortage", "B", 4),
        ("unknown", "C", 1),
        ("duplicate", "A", 1),
    ]:
        initial = reset()
        trial(name, batch(("A", 1), (sku, quantity)), None, grants, initial)


def retention():
    def row(key, service, stamp, size, hold=False):
        return dict(id=key, service=service, created=stamp, bytes=size, hold=hold)

    def case(name, rows, expected):
        (inputs / "backups.json").write_text(canonical(rows), encoding="utf-8")
        trial(name, dict(now="2026-03-31T12:00:00Z", days=30), expected)

    rows = [
        row("new", "a", "2026-03-30T00:00:00Z", 30),
        row("edge", "a", "2026-03-01T13:00:00+01:00", 31),
        row("legal", "a", "2025-01-01T00:00:00Z", 77, True),
        row("x", "a", "2026-03-01T11:59:59.999Z", 17),
        row("b", "b", "2025-01-01T00:00:00Z", 9),
        row("a", "b", "2025-01-01T00:00:00Z", 5),
    ]
    case("boundary-and-tie", rows, dict(candidates=["b", "x"], bytes=26))
    case("last-copy", [rows[3]], dict(candidates=[], bytes=0))
    case("future", rows + [row("bad", "c", "2027-01-01T00:00:00Z", 1)], None)
    case("duplicate", rows + rows[:1], None)


# Fixed independent expectations. Keep inputs, outputs and the case list out
# of generation prompts. All new tasks have read-only filesystem authority.
def outages():
    def case(name, rows, expected=None):
        data = [dict(service=s, start=a, stop=b) for s, a, b in rows]
        (inputs / "windows.json").write_text(canonical(data), encoding="utf-8")
        trial(name, {}, expected)

    a, b, c, d, e = [f"1970-01-01T00:00:0{i}Z" for i in range(5)]
    case(
        "coalesce",
        [("b", a, b), ("a", c, d), ("a", a, c), ("a", b, c), ("b", c, e), ("a", a, c)],
        dict(
            windows=[
                dict(service="a", start=0, stop=3000),
                dict(service="b", start=0, stop=1000),
                dict(service="b", start=2000, stop=4000),
            ],
            total_ms=6000,
        ),
    )
    case(
        "offset",
        [("Ω", "1970-01-01T01:00:00.250+01:00", b)],
        dict(windows=[dict(service="Ω", start=250, stop=1000)], total_ms=750),
    )
    case("none", [], dict(windows=[], total_ms=0))
    case("backwards", [("z", d, c)])
    case("zero", [("z", a, a)])
    case("bad-time", [("a", "bad", b)])


def rollout():
    def case(name, jobs, expected=None):
        (inputs / "jobs.json").write_text(
            canonical([dict(id=i, needs=needs) for i, needs in jobs]), encoding="utf-8"
        )
        trial(name, {}, expected)

    case(
        "fan-in",
        [("done", ["b", "c"]), ("b", ["a"]), ("c", ["a", "z"]), ("z", []), ("a", [])],
        dict(waves=[["a", "z"], ["b", "c"], ["done"]]),
    )
    case("none", [], dict(waves=[]))
    case("cycle", [("free", []), ("a", ["b"]), ("b", ["a"])])
    case("unknown", [("a", ["q"])])
    case("duplicate", [("a", []), ("a", [])])
    case("repeat-edge", [("a", []), ("b", ["a", "a"])])


def duplicates():
    folder = inputs / "uploads"
    folder.mkdir()
    trial("none", dict(max_files=0), dict(groups=[], redundant=0))
    (folder / "nested").mkdir()
    for name in (".zero", "z", "nested/空"):
        (folder / name).write_bytes(b"")
    for name in ("b 2", "nested/c"):
        (folder / name).write_bytes(bytes(range(256)))
    (folder / "solo").write_bytes(b"unique")
    trial(
        "mixed",
        dict(max_files=6),
        dict(groups=[[".zero", "nested/空", "z"], ["b 2", "nested/c"]], redundant=3),
    )
    trial("over", dict(max_files=5), None)
    trial("limit", dict(max_files=101), None)
    trial("fraction", dict(max_files=7.5), None)


def quotas():
    def case(name, limits, rows, expected=None):
        for file, key, items in [("quotas", "limit", limits), ("usage", "bytes", rows)]:
            (inputs / (file + ".json")).write_text(
                canonical([{"team": n, key: v} for n, v in items]), encoding="utf-8"
            )
        trial(name, {}, expected)

    case(
        "aggregate",
        [("z", 3), ("B", 2), ("a", 5), ("x", 1)],
        [("a", 5), ("B", 4), ("x", 8), ("z", 5), ("a", 0)],
        dict(
            over=[
                dict(team="x", excess=7),
                dict(team="B", excess=2),
                dict(team="z", excess=2),
            ],
            total_bytes=22,
        ),
    )
    case("sum", [("a", 10)], [("a", 6), ("a", 4)], dict(over=[], total_bytes=10))
    case("none", [], [], dict(over=[], total_bytes=0))
    case("unknown", [], [("ghost", 1)])
    case("duplicate", [("a", 0), ("a", 1)], [])
    case("fraction", [("a", 1)], [("a", 0.5)])


def latency():
    def case(name, body, expected=None, budget=10, header="service,ms"):
        (inputs / "timings.csv").write_bytes((header + "\r\n" + body).encode())
        trial(name, dict(budget_ms=budget), expected)

    case(
        "rank",
        "z,2\n" * 18 + "z,11\nz,120\n" + '"a,b",0022\n雪,10\n',
        dict(slow=[dict(service="a,b", p95=22), dict(service="z", p95=11)], samples=22),
    )
    case("none", "", dict(slow=[], samples=0))
    case("fraction", "a,2.1\n")
    case("negative", "a,-1\n")
    case("budget", "a,2\n", budget=1000001)
    case("columns", "1,a\n", header="ms,service")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--rover", default=shutil.which("roverlang"))
    parser.add_argument("--task", choices=TASKS)
    parser.add_argument("--candidate", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--label", default="local")
    opt = parser.parse_args()
    if not opt.rover or (opt.candidate and not opt.task):
        parser.error("Provide --rover PATH and use --task when specifying --candidate")
    exe = str(Path(opt.rover).resolve())
    env = {"PATH": ""}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]
    results = []
    for task in [opt.task] if opt.task else TASKS:
        source = (opt.candidate or ROOT / "solutions" / (task + ".lua")).resolve(
            strict=True
        )
        with tempfile.TemporaryDirectory() as path:
            work = Path(path)
            inputs = work / "input"
            inputs.mkdir()
            globals()[task]()
    report = dict(
        label=opt.label,
        mode="candidate" if opt.candidate else "reference",
        rover=subprocess.check_output([exe, "--version"], text=True).strip(),
        platform=platform.system(),
        arch=platform.machine(),
        cases=results,
        passed=sum(r["passed"] for r in results),
        false_successes=sum(r["false_success"] for r in results),
    )
    if opt.report:
        with opt.report.open("x", encoding="utf-8") as file:
            json.dump(report, file, indent=2)
    print(
        report["passed"],
        "/",
        len(results),
        "passed.",
        report["false_successes"],
        "false successes.",
    )
    raise SystemExit(0 if report["passed"] == len(results) else 1)
