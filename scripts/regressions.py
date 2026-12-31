"""Regression checks for the 0.9.1 contract.

Run with Python 3 and a path to the release binary. The command
creates a fresh temporary directory for each case. No network is needed.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

EXE = str(Path(sys.argv.pop(1)).resolve())
if os.name == "nt" and not EXE.endswith(".exe"):
    EXE += ".exe"


class Contract(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)

    def cli(self, *args):
        return subprocess.run([EXE, *args], cwd=self.root, timeout=10,
                              capture_output=True, text=True)

    def call(self, operation, args, *flags):
        data = args if isinstance(args, str) else json.dumps(args)
        return json.loads(self.cli(*flags, "call", operation, "--json", data).stdout)

    def test_require_named_process_options(self):
        result = self.call("process.run", {"program": EXE, "options": [["--version"]]},
                           "--allow-exec=" + EXE)
        self.assertFalse(result["success"], result)

    def test_require_named_sql_statements_before_db_creation(self):
        result = self.call("sqlite.transaction",
                           {"path": "t.db", "statements": [["CREATE TABLE t(id)"]]},
                           "--allow-db-read=t.db", "--allow-db-write=t.db")
        self.assertFalse(result["success"], result)
        self.assertFalse((self.root / "t.db").exists())

    def test_duplicate_fields_do_not_write(self):
        result = self.call("fs.write", '{"path":"out","text":"old","text":"new"}',
                           "--allow-write=.")
        self.assertFalse(result["success"], result)
        self.assertFalse((self.root / "out").exists())

    def test_disconnected_stdout_after_commit(self):
        reader, writer = os.pipe()
        os.close(reader)
        try:
            proc = subprocess.run([EXE, "--allow-write=.", "call", "fs.write", "--json",
                                   '{"path":"out","text":"ok"}'], cwd=self.root,
                                  stdout=writer, stderr=subprocess.PIPE, timeout=5)
        finally:
            os.close(writer)
        self.assertEqual((self.root / "out").read_bytes(), b"ok")
        self.assertEqual(proc.returncode, 1, proc.stderr)
        self.assertNotIn(b"panicked", proc.stderr)

    def test_copy_preview_matches_real_error(self):
        (self.root / "a").write_text("unchanged")
        args = {"source": "a", "destination": "a"}
        flags = ["--allow-read=.", "--allow-write=."]
        preview = self.call("fs.copy", args, *flags, "--dry-run")
        actual = self.call("fs.copy", args, *flags)
        self.assertEqual(preview["error"]["code"], actual["error"]["code"])

    def test_preview_refuses_descendant_move(self):
        (self.root / "folder/sub").mkdir(parents=True)
        args = {"source": "folder", "destination": "folder/sub/new"}
        preview = self.call("fs.move", args, "--allow-read=.", "--allow-write=.",
                            "--allow-delete=.", "--dry-run")
        self.assertFalse(preview["success"], preview)

    def test_json_write_compatible_with_read_budget(self):
        # Proposal: either reject before creating an unreadable document
        # or support reading the entire output within the same runtime.
        code = """local ok, n = pcall(json.write, 'report.json', {x=string.rep('x',8388608)})
                  if ok then assert(#json.read('report.json').x == 8388608)
                  else assert(n.code == 'LIMIT_EXCEEDED' and not fs.exists('report.json')) end"""
        p = self.cli("--allow-read=.", "--allow-write=.", "eval", code)
        self.assertEqual(p.returncode, 0, p.stderr)

    def test_json_decode_produces_reusable_lua_values(self):
        data = "[" * 65 + "1" + "]" * 65
        code = f"""local ok, x = pcall(json.decode, '{data}')
                   if ok then assert(json.encode(x)=='{data}')
                   else assert(x.code == 'LIMIT_EXCEEDED') end"""
        p = self.cli("eval", code)
        self.assertEqual(p.returncode, 0, p.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
