"""Versioned wire contract. Updating the baseline is an explicit review step."""
import json
import os
from pathlib import Path
import subprocess
import sys

repo = Path(__file__).resolve().parents[1]
exe = repo / "target/release" / ("roverlang.exe" if os.name == "nt" else "roverlang")
baseline = repo / "docs/api-v1.json"


def run(*args, data=None):
    return subprocess.check_output([exe, *args], input=data, timeout=15, cwd=repo)


arch = run("system", "arch").decode()
if os.getenv("EXPECTED_ARCH"):
    assert arch == os.environ["EXPECTED_ARCH"], arch
tools = json.loads(run("api", "--json"))
assert len(tools) == 53
assert json.loads(run("run", "examples/workflow.lua", "--input-json", "-", "--", "ci",
                      data=b'{"count":3}')) == {"success": True, "result": {"target": "ci", "count": 3}}
session = [
    dict(id=0, method="initialize", params=dict(protocolVersion="2025-11-25",
         capabilities={}, clientInfo=dict(name="contract", version="1"))),
    dict(method="notifications/initialized"),
    dict(id=1, method="tools/list"),
    dict(id=2, method="tools/call", params={"name": "time.format", "arguments": {"milliseconds": 0}}),
]
wire = "".join(json.dumps(dict(jsonrpc="2.0", **r)) + "\n" for r in session)
_, listing, response = [json.loads(line) for line in run("mcp", data=wire.encode()).splitlines()]
listed = listing["result"]["tools"]
assert len(listed) == len(tools)
for op, tool in zip(tools, listed):
    assert op["name"] == tool["name"] and op["input_schema"] == tool["inputSchema"]
    assert op["dry_run"] == tool["_meta"]["roverlang/dryRun"]
    assert op["output_schema"] == tool["outputSchema"]["properties"]["result"]
snapshot = dict(schema_version=1, operations=tools, mcp_example=response)
if sys.argv[1:] == ["--update"]:
    baseline.write_text(json.dumps(snapshot, sort_keys=True, indent=2) + "\n", encoding="utf-8")
assert snapshot == json.loads(baseline.read_text(encoding="utf-8"))
print("Contract v1 verified", arch, len(tools))
