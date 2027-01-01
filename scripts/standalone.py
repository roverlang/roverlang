"""Run a release acceptance test outside the checkout with an empty PATH.

Python is the external verifier only. No part of Roverlang loads this script.
"""
from http.server import BaseHTTPRequestHandler, HTTPServer
import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import tarfile
import tempfile
from threading import Thread
import time
import zipfile

REPO = Path(__file__).resolve().parents[1]
NAME = "roverlang.exe" if os.name == "nt" else "roverlang"


def imports(binary):
    """Use host tooling to record dependencies before clearing the child's PATH."""
    if os.name == "nt":
        finder = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
        base = subprocess.check_output(
            [finder, "-latest", "-products", "*", "-requires",
             "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath"],
            text=True,
        ).strip()
        dumpbin = sorted(Path(base).glob("VC/Tools/MSVC/*/bin/Hostx64/x64/dumpbin.exe"))[-1]
        args = [dumpbin, "/dependents"]
    else:
        args = ["otool", "-L"] if platform.system() == "Darwin" else ["ldd"]
    report = subprocess.check_output([*args, binary], text=True)
    print(report)
    # Record the actual platform used for offline acceptance on each release.
    if platform.system()=="Linux":
        os_release=platform.freedesktop_os_release()
        print("PLATFORM",os_release["PRETTY_NAME"],os.confstr("CS_GNU_LIBC_VERSION"))
    elif os.name=="nt":
        print("PLATFORM",platform.version())
    else:
        print("PLATFORM",platform.mac_ver()[0])
    # Exclude the executable path itself, which may contain a checkout or
    # temporary directory with "lua" in its name.
    libraries = "\n".join(line.lower() for line in report.splitlines()
                          if line.startswith((" ", "\t")))
    assert "liblua" not in libraries and "lua5" not in libraries, report
    assert "sqlite" not in libraries, report
    if os.name == "nt":
        assert "vcruntime" not in report.lower(), report


class Fixture(BaseHTTPRequestHandler):
    """Serve only fixed test bytes, never the contents of the checkout."""

    bundle = b""

    def do_GET(self):
        items = {"/manifest.json": b'{"bytes":3}', "/artifact.bin": bytes([0, 128, 255])}
        items["/bundle.zip"] = self.bundle
        data = items.get(self.path, b"")
        self.send_response(200 if data else 404)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


def verify(work, package=None):
    """Repeat the tests on unpacked examples when qualifying an archive."""
    source = package or REPO
    executable = package / NAME if package else REPO / "target/release" / NAME
    binary = Path(shutil.copy2(executable, work))
    imports(binary)
    env = {"PATH": ""}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]

    def run(*args):
        process = subprocess.run(
            [binary, *args], cwd=work, env=env, capture_output=True, timeout=15
        )
        assert process.returncode == 0, (args, process.stderr, process.stdout)
        return process.stdout.decode("utf-8")

    # Discover how to read a file before supplying any Lua or project files.
    assert "guide" in run("--help")
    assert "fs.read" in run("guide")
    schema = json.loads(run("api", "fs.read", "--json"))
    assert schema["permissions"] == ["filesystem.read"]
    assert schema["input_schema"]["required"] == ["path"]
    request = schema["example"]
    (work / request["path"]).write_bytes(b"hello\r\n")
    reply = run("--allow-read=.", "call", schema["name"], "--json", json.dumps(request))
    assert json.loads(reply) == {"success": True, "result": "hello\r\n"}

    # Check all six data modules together against an independent result.
    shutil.copy2(source / "examples/data.lua", work)
    assert not run("check", "data.lua")
    assert json.loads(run("run", "data.lua")) == [{
        "id": "001", "label": "雪", "label_base64": "6Zuq",
        "utc": "2024-02-29T00:00:00Z",
    }]

    (work / "src").mkdir()
    (work / "src" / "release.txt").write_bytes(b"abc")
    for example in ("hello.lua", "filesystem.lua", "build.lua"):
        shutil.copy2(source / "examples" / example, work)
        assert not run("check", example)
        output = run("--allow-read=.", "--allow-write=.", "run", example)
        if example == "hello.lua":
            assert output.strip() == "Hello from Roverlang!"
    assert (work / "out/summary.txt").read_bytes() == b"HELLO\r\n"
    report = json.loads((work / "out/report.json").read_text(encoding="utf-8"))
    assert report["files"] == [{"name": "release.txt", "bytes": 3}]

    # Exercise removal only in this isolated directory. The example creates
    # a unique subtree and must leave the pre-existing inventory intact.
    shutil.copy2(source / "examples/tree.lua", work)
    before = set(work.iterdir())
    assert not run("check", "tree.lua")
    files = run("--allow-read=.", "--allow-write=.", "--allow-delete=.", "run", "tree.lua")
    assert json.loads(files) == ["sample.txt"]
    assert set(work.iterdir()) == before

    # Launch the copied binary by exact path without a shell or PATH lookup.
    shutil.copy2(source / "examples/process.lua", work)
    env["ROVER_EXE"] = str(binary)
    assert not run("check", "process.lua")
    version = run("--allow-env=ROVER_EXE", f"--allow-exec={binary}", "run", "process.lua")
    assert version.strip() == run("--version").strip()

    # The verifier supplies a loopback service. No Internet access is needed.
    shutil.copy2(source / "examples/http.lua", work)
    assert not run("check", "http.lua")
    # Build the input with an independent implementation. The executable
    # should also produce archives readable by standard Python tools.
    shutil.copy2(source / "examples/archive.lua", work)
    assert not run("check", "archive.lua")
    member = "nested/雪.bin"
    payload = bytes(range(256))
    fixture = io.BytesIO()
    with zipfile.ZipFile(fixture, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(member, payload)
    Fixture.bundle = fixture.getvalue()
    env["ROVER_SHA256"] = hashlib.sha256(Fixture.bundle).hexdigest()

    with HTTPServer(("127.0.0.1", 0), Fixture) as server:
        origin = f"http://127.0.0.1:{server.server_port}"
        env["ROVER_ORIGIN"] = origin
        worker = Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            result = run("--allow-env=ROVER_ORIGIN", f"--allow-net-read={origin}",
                         "--allow-write=.", "run", "http.lua")
            assert result.strip() == "3"
            assert (work / "artifact.bin").read_bytes() == bytes([0, 128, 255])
            count = run("--allow-env=ROVER_ORIGIN", "--allow-env=ROVER_SHA256",
                        f"--allow-net-read={origin}", "--allow-read=.", "--allow-write=.",
                        "run", "archive.lua")
            assert int(count) == len(payload)
            assert (work / "restored" / member).read_bytes() == payload
            with zipfile.ZipFile(work / "copy.zip") as archive:
                assert archive.read(member) == payload
            with tarfile.open(work / "copy.tar.gz", "r:gz") as archive:
                assert archive.extractfile(member).read() == payload
            assert gzip.decompress((work / "copy.tar.gz").read_bytes()) == (work / "copy.tar").read_bytes()
        finally:
            server.shutdown()
            worker.join()

    # Exercise a constraint rollback and read committed data from a second
    # process. Only the exact database grants are supplied to the Lua script.
    shutil.copy2(source / "examples/sqlite.lua", work)
    assert not run("check", "sqlite.lua")
    read = "--allow-db-read=tasks.db"
    expected = [{"id": 1, "name": "Review O'Brien's build 雪", "done": 1}]
    assert json.loads(run(read, "--allow-db-write=tasks.db", "run", "sqlite.lua")) == expected
    request = {"path": "tasks.db", "sql": "SELECT * FROM tasks WHERE id = ?", "params": [1]}
    reply = json.loads(run(read, "call", "sqlite.query", "--json", json.dumps(request)))
    assert reply == {"success": True, "result": expected}
    assert (work / "tasks.db").read_bytes().startswith(b"SQLite format 3\0")
    version = run(read, "sqlite", "query", "tasks.db", "SELECT sqlite_version() AS version")
    print("Bundled SQLite", json.loads(version)[0]["version"])

    # These warm starts include process creation and an empty Lua execution.
    samples = []
    for _ in range(25):
        start = time.perf_counter_ns()
        run("eval", "")
        samples.append((time.perf_counter_ns() - start) / 1e6)
    print(json.dumps({"os": report["os"], "arch": report["arch"],
                      "bytes": binary.stat().st_size,
                      "median_start_ms": round(statistics.median(samples), 3)}))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        verify(Path(directory))
