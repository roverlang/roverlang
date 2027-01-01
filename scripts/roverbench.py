"""Replay fixed sources in clean directories. No package installs or model calls.

Raw JSON is printed for collection by CI. Only Roverlang correctness failures
fail the build. Missing or failing comparison tools stay visible in the report.
"""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

REPO = Path(__file__).resolve().parents[1]
ROVER = REPO / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
TASKS = REPO / "benchmarks/tasks"
CASES = ("read", "json", "inventory", "child", "missing")
TIMEOUT = 15


def fixture(work, case):
    folder = work / "input"
    folder.mkdir()
    if case == "read":
        expected = "hello, 雪\n\n".encode()
        (folder / "hello world.txt").write_bytes(expected)
        return expected
    if case == "json":
        obj = {"build": 1, "keep": ["雪", True, None, {"id": "001"}]}
        (folder / "config.json").write_bytes(json.dumps(obj).encode())
        return dict(obj, build=7)
    if case == "inventory":
        for name in ("z", ".hidden", "a file"):
            (folder / name).write_bytes(b"fixture")
        return b".hidden\na file\nz\n"
    if case == "child":
        # Exit 7 only if both arguments arrived literally. A command that
        # reports success without inspecting the child will fail the oracle.
        (folder / "child.py").write_bytes(
            b"import sys\n"
            b"if sys.argv[1:] != ['two words', '$(literal)']: sys.exit(9)\n"
            b"sys.stderr.buffer.write(b'expected failure\\n')\nsys.exit(7)\n"
        )
        return b"7:expected failure\n"
    return None


def inventory(root):
    return {p.relative_to(root).as_posix(): p.read_bytes() if p.is_file() else None
            for p in root.rglob("*")}


def program(name, exe, source, case):
    if name == "roverlang":
        flags = ["--allow-env=BENCH_TASK", "--allow-write=."]
        flags += (["--allow-env=BENCH_PY", f"--allow-exec={sys.executable}"]
                  if case == "child" else ["--allow-read=input"])
        return [exe, *flags, "run", source]
    if name == "powershell":
        return [exe, "-NoProfile", "-NonInteractive", "-File", source]
    if name == "deno":
        return [exe, "run", "--no-config", "--no-prompt", "--allow-env=BENCH_TASK,BENCH_PY",
                "--allow-read=input", "--allow-write=out", f"--allow-run={sys.executable}", source]
    if name == "python":
        return [exe, "-I", "-S", source]
    return [exe, source]


def trial(name, exe, source, case):
    with tempfile.TemporaryDirectory() as path:
        root = Path(path)
        expected = fixture(root, case)
        before = inventory(root)
        command = program(name, exe, source, case)
        env = dict(os.environ, BENCH_TASK=case, BENCH_PY=sys.executable)
        # Keep credentials and unrelated runner settings out of the fixtures.
        env = {k: v for k, v in env.items() if k.upper() in {
            "BENCH_TASK", "BENCH_PY", "PATH", "SYSTEMROOT", "WINDIR", "COMSPEC",
            "TMP", "TEMP", "TMPDIR", "HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA",
            "PROGRAMFILES", "PROGRAMFILES(X86)", "PATHEXT", "SYSTEMDRIVE", "LANG", "LC_ALL",
        }}
        start = time.perf_counter_ns()
        try:
            proc = subprocess.run(command, cwd=root, env=env, capture_output=True, timeout=TIMEOUT)
        except (OSError, subprocess.TimeoutExpired) as exc:
            return {"pass": False, "error": type(exc).__name__}
        ms = round((time.perf_counter_ns() - start) / 1e6, 3)
        after = inventory(root)
        actual = after.pop("out", None) if case != "missing" else None
        if case == "json" and actual is not None:
            try:
                actual = json.loads(actual)
            except (ValueError, UnicodeError):
                actual = None
        # A crash or unrelated launch error must never pass the negative case.
        missing = any(marker in proc.stderr.lower() for marker in (
            b"fs_not_found", b"filenotfound", b"missing input", b"could not find",
            b"cannot find", b"no such file", b"notfound",
        ))
        status = (proc.returncode != 0 and missing
                  if case == "missing" else proc.returncode == 0)
        passed = status and before == after and actual == expected
        return {"pass": passed, "ms": ms, "exit": proc.returncode,
                "unchanged": before == after, "expected_output": actual == expected,
                "false_success": proc.returncode == 0 and not passed}


def replay(name, exe, filename):
    source = TASKS / filename
    record = {"source": filename, "sha256": hashlib.sha256(source.read_bytes()).hexdigest()}
    if not exe:
        return dict(record, unavailable="not on PATH")
    try:
        version = subprocess.run([exe, "--version"], capture_output=True, timeout=10, check=True)
        record["version"] = (version.stdout or version.stderr).decode(errors="replace").splitlines()[0]
    except (OSError, subprocess.SubprocessError, IndexError):
        return dict(record, unavailable="version probe failed")
    results = {}
    for case in CASES:
        if name == "bash" and case == "json" and not shutil.which("jq"):
            results[case] = {"unavailable": "jq not on PATH"}
        else:
            results[case] = trial(name, exe, source, case)
    eligible = [r for r in results.values() if "pass" in r]
    return dict(record, trials=results, eligible=len(eligible),
                passed=sum(r["pass"] for r in eligible),
                false_successes=sum(r.get("false_success", False) for r in eligible))


def resident_bytes(pid):
    if os.name != "nt":
        return int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(pid)])) * 1024
    # Ask Windows for the working set of the initialized MCP process.
    from ctypes import wintypes
    kernel = ctypes.WinDLL("kernel32")
    kernel.OpenProcess.restype = wintypes.HANDLE
    handle = kernel.OpenProcess(0x410, False, pid)
    if not handle:
        return None
    class Counters(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("faults", wintypes.DWORD),
                    ("peak", ctypes.c_size_t), ("working", ctypes.c_size_t),
                    ("other", ctypes.c_size_t * 6)]
    stats = Counters()
    stats.cb = ctypes.sizeof(stats)
    try:
        if ctypes.WinDLL("psapi").GetProcessMemoryInfo(
                wintypes.HANDLE(handle), ctypes.byref(stats), stats.cb):
            return stats.working
    finally:
        kernel.CloseHandle(wintypes.HANDLE(handle))
    return None


def measurements():
    times = []
    for _ in range(101):
        start = time.perf_counter_ns()
        subprocess.run([ROVER, "eval", ""], check=True, capture_output=True, timeout=TIMEOUT)
        times.append(round((time.perf_counter_ns() - start) / 1e6, 3))
    with subprocess.Popen([ROVER, "mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        try:
            for msg in [
                {"id": 0, "method": "initialize", "params": {"protocolVersion": "2025-11-25",
                 "capabilities": {}, "clientInfo": {"name": "roverbench", "version": "1"}}},
                {"method": "notifications/initialized"}, {"id": 1, "method": "tools/list"},
            ]:
                proc.stdin.write((json.dumps(dict(msg, jsonrpc="2.0")) + "\n").encode())
                proc.stdin.flush()
                if "id" in msg:
                    response = json.loads(proc.stdout.readline())
                    assert response["id"] == msg["id"] and "result" in response
            assert len(response["result"]["tools"]) == 53
            rss = resident_bytes(proc.pid)
        finally:
            proc.stdin.close()
            proc.wait(timeout=TIMEOUT)
    return {"bytes": ROVER.stat().st_size, "mcp_idle_rss": rss, "first_ms": times[0],
            "median_ms": statistics.median(times[1:]), "p95_ms": sorted(times[1:])[94],
            "warm_ms": times[1:]}


if __name__ == "__main__":
    report = {"os": platform.system(), "arch": platform.machine(), "platform": platform.platform(),
              "cpu": platform.processor() or platform.machine(), "mode": "fixed-source replay",
              "timeout_seconds": TIMEOUT, "attempts": 1, "runtime_installs": 0,
              "runtimes": {}, "rover": measurements()}
    for name, exe, source in [
        ("roverlang", ROVER, "rover.lua"), ("python", sys.executable, "python.py"),
        ("bash", shutil.which("bash"), "bash.sh"), ("powershell", shutil.which("pwsh"), "powershell.ps1"),
        ("deno", shutil.which("deno"), "deno.ts"),
    ]:
        report["runtimes"][name] = replay(name, exe, source)
    # Preserve the measurements even when a host misses a target. Timing
    # varies with runner contention, so report it separately from correctness.
    metrics = report["rover"]
    report["targets"] = {
        "size": metrics["bytes"] < 15 * 1024**2,
        "startup": metrics["median_ms"] < 20,
        "idle": metrics["mcp_idle_rss"] is not None and metrics["mcp_idle_rss"] < 15 * 1024**2,
    }
    print("ROVERBENCH " + json.dumps(report, separators=(",", ":"), sort_keys=True))
    assert report["runtimes"]["roverlang"]["passed"] == len(CASES)
    assert report["targets"]["size"]
    for key, passed in report["targets"].items():
        if not passed:
            print(f"::warning::Review RoverBench target {key}")
