"""Independent postconditions for agent-authored workflow replay."""
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")


def verify(binary=BIN):
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        env = {"PATH": ""}
        if os.name == "nt":
            env["SystemRoot"] = os.environ["SystemRoot"]

        def launch(job, grants, data=None, fail=False):
            source = ROOT / "benchmarks/workflows" / (job + ".lua")
            p = subprocess.run([binary, *grants, "run", source, "--input-json", "-"],
                               input=json.dumps(data).encode(), cwd=root, env=env,
                               timeout=15, capture_output=True)
            result = json.loads(p.stdout)
            assert p.returncode == int(fail) and result["success"] != fail, result
            return result.get("result")

        files = root / "artifacts"
        (files / "sub").mkdir(parents=True)
        for name in ("a file", "sub/雪", "other"):
            (files / name).write_bytes(b"one" if name == "other" else b"two")
        expected = {hashlib.sha256(b"two").hexdigest(): ["a file", "sub/雪"]}
        assert launch("inventory", ["--allow-read=artifacts"]) == expected

        grants = ["--allow-read=.", "--allow-write=."]
        bundle = root / "bundle.zip"
        with zipfile.ZipFile(bundle, "w") as archive:
            archive.writestr("a/b", b"sample")
        launch("stage", grants, {"digest": "0"*64}, fail=True)
        assert not (root / "staged").exists()
        digest = hashlib.sha256(bundle.read_bytes()).hexdigest()
        assert launch("stage", grants, {"digest": digest}) == {"bytes": 6, "files": ["a/b"]}
        assert (root / "staged/a/b").read_bytes() == b"sample"

        db = root / "jobs.db"
        conn = sqlite3.connect(db)
        conn.execute("CREATE TABLE jobs(id TEXT PRIMARY KEY, label TEXT)")
        conn.close()
        grants = ["--allow-read=.", "--allow-db-read=jobs.db", "--allow-db-write=jobs.db"]
        batch = root / "batch.csv"
        batch.write_bytes(b'id,label\n001,"a,b"\n002,ok\n')
        assert launch("import", grants) == [1, 1]
        batch.write_bytes(b"id,label\n003,new\n001,duplicate\n")
        launch("import", grants, fail=True)
        conn = sqlite3.connect(db)
        assert conn.execute("SELECT * FROM jobs ORDER BY id").fetchall() == [
            ("001", "a,b"), ("002", "ok")]
        conn.close()
        print("Workflow replay passed: inventory, staging, import and two refusal paths")


if __name__ == "__main__":
    verify()
