"""Run exactly the example embedded in the installed guide, including its host calls."""

from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import threading

root = Path(__file__).resolve().parents[1]
exe = root / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
guide = subprocess.check_output([exe, "guide"]).decode().replace("\r\n", "\n")
source = (root / "examples/guide.lua").read_text(encoding="utf-8")
assert source in guide
modules = {
    op["name"].split(".")[0]
    for op in json.loads(subprocess.check_output([exe, "api", "--json"]))
}
assert modules <= set(re.findall(r"\b(\w+)\.\w+\(", source))


class Status(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == "/status" else 404)
        self.end_headers()
        self.wfile.write(b'{"ok":true}')


with (
    tempfile.TemporaryDirectory() as work,
    HTTPServer(("127.0.0.1", 0), Status) as server,
):
    path = Path(work)
    (path / "input").mkdir()
    (path / "input/note.txt").write_bytes(b"ok")
    (path / "guide.lua").write_text(source, encoding="utf-8")
    origin = f"http://127.0.0.1:{server.server_port}"
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        subprocess.run([exe, "check", "guide.lua"], cwd=work, check=True, timeout=10)
        output = subprocess.check_output(
            [
                exe,
                "--allow-read=.",
                "--allow-write=.",
                "--allow-db-read=demo.db",
                "--allow-db-write=demo.db",
                "--allow-env=ROVER_EXE",
                f"--allow-exec={exe}",
                f"--allow-net={origin}",
                "run",
                "guide.lua",
                "--input-json",
                "-",
            ],
            input=json.dumps(dict(origin=origin)).encode(),
            cwd=work,
            timeout=15,
            env=dict(os.environ, ROVER_EXE=str(exe)),
        )
        result = json.loads(output)["result"]
        assert result["os"] and result["ids"] == [] and result["next"] is None
        print("Guide passed", len(modules), "modules")
    finally:
        server.shutdown()
