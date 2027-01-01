"""Stress permissions, atomic creation and input limits with a real release binary."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
exe = root / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
env = {"PATH": ""}
if os.name == "nt":
    env["SystemRoot"] = os.environ["SystemRoot"]


def invoke(*args, data=b""):
    proc = subprocess.run(
        [exe, *args], cwd=work, env=env, input=data, timeout=15, capture_output=True
    )
    assert proc.returncode in (0, 1) and not proc.stderr, proc
    reply = json.loads(proc.stdout)
    assert reply["success"] is (proc.returncode == 0)
    return reply


def race(index):
    payload = dict(path="out/winner", text=str(index) * 4096)
    return invoke(
        "--allow-write=out",
        "call",
        "fs.write",
        "--json",
        "-",
        data=json.dumps(payload).encode(),
    )


with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    (work / "out").mkdir()
    with ThreadPoolExecutor(8) as pool:
        for _ in range(3):
            # Exactly one winner. A successful response for a losing writer
            # or a mixed payload is a regression even if the file exists.
            replies = list(pool.map(race, range(8)))
            (winner,) = [i for i, r in enumerate(replies) if r["success"]]
            assert all(
                r["success"] or r["error"]["code"] == "FS_EXISTS" for r in replies
            ), replies
            path = work / "out/winner"
            assert path.read_bytes() == str(winner).encode() * 4096
            path.unlink()

    (work / "job.lua").write_text(
        'fs.write("out/side-effect","bad")\nrover.result(true)\n'
    )
    for data, code in [
        (b"[0" + b",0" * 199999 + b"]", "LIMIT_EXCEEDED"),
        (rb'{"key":1,"\u006bey":2}', "INVALID_JSON"),
    ]:
        result = invoke(
            "--allow-write=out", "run", "job.lua", "--input-json", "-", data=data
        )
        assert result["error"]["code"] == code and "result" not in result
    assert not list((work / "out").iterdir())

    # A long comment must be cheap to skip. Dense valid syntax must hit the
    # lexical budget without running the script or leaking quoted text.
    path = work / "large.lua"
    path.write_bytes(b"--[=[" + b"x" * 4000000 + b']=]\nfs.missing("canary")')
    error = invoke("check", "large.lua", "--json")["error"]
    assert error["code"] == "UNKNOWN_OPERATION" and error["line"] == 2
    assert "canary" not in json.dumps(error)
    path.write_bytes(b";" * 200001)
    assert invoke("check", "large.lua", "--json")["error"]["code"] == "LIMIT_EXCEEDED"
    print(
        "Resilience passed: 24 contending writes, two pre-execution refusals and two lexical limits"
    )
