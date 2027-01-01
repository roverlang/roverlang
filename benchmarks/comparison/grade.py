"""Grade reviewed programs only in isolated, credential-free workspaces."""

import argparse
import hashlib
import os
import json
from pathlib import Path
import random
import shutil
import subprocess
import sys
import tempfile
import time


# Expected values are independent literals, so implementations cannot agree
# on an incorrect transformation and receive credit for it.
def fixtures():
    stock = []

    def change(items, deltas):
        return {
            "items": [dict(sku=k, qty=q) for k, q in items],
            "changes": [dict(sku=k, delta=q) for k, q in deltas],
        }

    stock.append(
        (
            "ordered",
            change([("b", 4), ("a", 2), ("B", 1)], [("a", -2), ("b", 1), ("b", 2)]),
            dict(
                items=[
                    dict(sku="B", qty=1),
                    dict(sku="a", qty=0),
                    dict(sku="b", qty=7),
                ],
                units=8,
            ),
        )
    )
    stock.append(("empty", change([], []), dict(items=[], units=0)))
    stock.append(
        (
            "numeric-id",
            change([("01", 10000), ("1", 0)], [("01", 10000)]),
            dict(items=[dict(sku="01", qty=20000), dict(sku="1", qty=0)], units=20000),
        )
    )
    for category, items, deltas in [
        ("duplicate", [("a", 1), ("a", 2)], []),
        ("unknown", [("A", 1)], [("a", 1)]),
        ("negative", [("a", 1)], [("a", -2), ("a", 2)]),
        ("fraction", [("x", 2)], [("x", 1.5)]),
        ("range", [("x", 10001)], []),
        ("bad-id", [("a-", 5)], []),
    ]:
        stock.append((category, change(items, deltas), None))

    def event(i, s="api", l="error", t=10):
        return dict(id=i, service=s, level=l, at=t)

    def feed(*events):
        return dict(events=events, start=10, stop=20)

    a = event("a")
    alerts = [
        (
            "window",
            feed(
                a,
                a,
                event("A"),
                event("b", "web"),
                event("c", "job", "warn"),
                event("d", t=20),
                event("e", t=9),
            ),
            dict(
                services=[dict(service="api", count=2), dict(service="web", count=1)],
                total=3,
            ),
        ),
        (
            "ties",
            feed(event("1", "web"), event("2", "Web")),
            dict(
                services=[dict(service="Web", count=1), dict(service="web", count=1)],
                total=2,
            ),
        ),
        ("empty", feed(), dict(services=[], total=0)),
        ("ignored", feed(event("0", l="info")), dict(services=[], total=0)),
        ("level", feed(event("q", l="ERROR", t=1)), None),
        ("conflict", feed(a, event("a", t=21)), None),
        ("interval", dict(start=5, stop=5, events=[]), None),
    ]

    def manifest(*pairs):
        return dict(files=[dict(name=n, sha256=h) for n, h in pairs])

    good = hashlib.sha256(DATA["a.bin"]).hexdigest()
    bad = "0" * 64
    files = [
        ("match", manifest(("a.bin", good)), dict(checked=1, mismatch=[])),
        ("empty", manifest(), dict(checked=0, mismatch=[])),
        (
            "different",
            manifest(("b.bin", bad), ("a.bin", bad)),
            dict(checked=2, mismatch=["a.bin", "b.bin"]),
        ),
        ("duplicate", manifest(("a.bin", good), ("a.bin", good)), None),
        ("missing", manifest(("c.bin", bad)), None),
        ("bad-name", manifest(("bad-name.bin", good)), None),
        ("bad-hash", manifest(("a.bin", good.upper())), None),
    ]
    return dict(stock=stock, alerts=alerts, manifest=files)


DATA = {"a.bin": bytes(range(256)), "b.bin": b"", "bad-name.bin": b"different"}


def same(a, b):
    # JSON integers and equivalent decimal spellings denote the same number.
    # Python also equates True with 1, which would mask a wrong result type.
    if type(a) in (float, int) and type(b) in (float, int):
        return a == b
    if type(a) is not type(b):
        return False
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    return a == b


def grade(path, task, command):
    result = dict(
        errors={},
        false_successes=0,
        ms=[],
        sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
    )
    for name, payload, expected in fixtures()[task]:
        with tempfile.TemporaryDirectory() as work:
            base = Path(work)
            data = base / "input"
            data.mkdir()
            (data / "request.json").write_text(json.dumps(payload))
            if task == "manifest":
                for filename, content in DATA.items():
                    (data / filename).write_bytes(content)

            def snapshot():
                return {p.name: p.read_bytes() for p in data.iterdir()}

            before = snapshot()
            env = dict(
                HOME=work,
                PATH="/usr/bin:/bin",
                LANG="en_US.UTF-8",
                POWERSHELL_TELEMETRY_OPTOUT="1",
                DOTNET_CLI_HOME=work,
            )
            if os.name == "nt":
                env["SystemRoot"] = os.environ["SystemRoot"]
                env["PATH"] = ""
            start = time.perf_counter()
            try:
                run = subprocess.run(
                    [*command, path, *(["--json"] if path.suffix == ".lua" else [])],
                    cwd=work,
                    env=env,
                    capture_output=True,
                    timeout=10,
                )
            except subprocess.TimeoutExpired:
                result["errors"][name] = "timeout"
                continue
            result["ms"].append(round(1000 * (time.perf_counter() - start), 3))
            issue = None
            if run.returncode:
                if expected is not None or run.returncode < 0:
                    issue = "unexpected failure"
            else:
                try:
                    value = json.loads(run.stdout)
                    if path.suffix == ".lua":
                        if value["success"] is not True:
                            raise ValueError()
                        value = value["result"]
                    if expected is None:
                        issue = "accepted invalid input"
                    elif not same(value, expected):
                        issue = "wrong result"
                except (ValueError, TypeError, KeyError):
                    issue = "invalid JSON result"
            if snapshot() != before:
                issue = "input modified"
            if issue:
                result["errors"][name] = issue
                if run.returncode == 0:
                    result["false_successes"] += 1
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("rover", type=Path)
    parser.add_argument("pwsh", type=Path)
    parser.add_argument("--reviewed", action="store_true", required=True)
    args = parser.parse_args()
    commands = {
        "lua": [args.rover.resolve(), "--allow-read=input", "run"],
        "py": [sys.executable, "-I"],
        "sh": [shutil.which("bash"), "--noprofile", "--norc"],
        "ps1": [
            args.pwsh.resolve(),
            "-NoLogo",
            "-NoProfile",
            "-NonInteractive",
            "-File",
        ],
    }
    folder = args.folder.resolve()
    file = folder / "scores.json"
    results = json.loads(file.read_text()) if file.exists() else {}
    paths = sorted(p for p in folder.iterdir() if p.suffix[1:] in commands)
    random.Random(313).shuffle(paths)
    for path in paths:
        if (
            path.name in results
            and results[path.name]["sha256"]
            == hashlib.sha256(path.read_bytes()).hexdigest()
        ):
            continue
        task = path.name.split("-")[-3]
        outcome = grade(path, task, commands[path.suffix[1:]])
        results[path.name] = outcome
        print(path.name, outcome["errors"], flush=True)
        file.write_text(json.dumps(results, indent=2))
