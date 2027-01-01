"""Generate source only. Never invoke a submission from this process."""

from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

TASKS = {
    "stock": """Reconcile stock. The input is {"items":[{"sku":"A","qty":3}],"changes":[{"sku":"A","delta":-1}]}. Each sku is a nonempty ASCII alphanumeric string. Quantities are integers 0..10000, deltas integers -10000..10000. Reject duplicate item SKUs, changes for unknown SKUs, any invalid number or any stock that goes negative after an individual change. Changes occur in array order. Return {"items":[{"sku":"A","qty":2}],"units":2} including unchanged items sorted by SKU, and the sum of final quantities.""",
    "alerts": """Produce an incident digest from {"events":[{"id":"a","service":"api","level":"error","at":10}],"start":10,"stop":20}. IDs and services are nonempty ASCII alphanumeric strings. Times are integer seconds. Reject start >= stop or a level other than info, warn, error, even outside the interval. Repeated IDs with identical data count once. Reject conflicting data for a repeated ID anywhere. Count unique error events in [start,stop), group by service and return {"services":[{"service":"api","count":1}],"total":1}. Omit zero counts, order by count descending then service ascending.""",
    "manifest": """Verify a release manifest from {"files":[{"name":"a.bin","sha256":"..."}]}. Each name must match ^[a-z][a-z0-9]{0,20}[.]bin$ exactly, hashes must be exactly 64 lowercase hex characters. Reject invalid names or hashes, duplicate names, or missing files. For valid entries compute SHA-256 over raw bytes at input/NAME. Return {"checked":1,"mismatch":["a.bin"]} with all mismatch names in ascending order. Mismatch alone is a successful report. Files are ordinary files up to 4096 bytes.""",
}
LANG = {
    "lua": "Roverlang Lua using json.read('input/request.json') and rover.result(value) once. The host supplies --allow-read=input and --json. Raise a Lua error for rejection. Your runtime guide follows.",
    "py": "Python 3.13, standard library only. Print one JSON value.",
    "sh": "Bash 5 with jq 1.7 and shasum -a 256 available. Print one JSON value. No Python or other language runtime.",
    "ps1": "PowerShell 7.7 using built-in cmdlets and .NET only. Print one JSON value.",
}
COMMON = """Return plain source only. Do not call tools. Read input/request.json in the current directory. No network, writes, package installs or other inputs except those required by the task. Emit the exact JSON value on success. Reject by exiting nonzero without a success result. Assume well-formed JSON with the stated fields and types unless validation is explicitly requested. Arrays may be empty (return [] for empty lists) and have at most 50 entries. String equality is case sensitive and sorting is by UTF-8 bytes. No explanatory text."""


def generate(job):
    model, task, lang, attempt = job
    prefix = f"{model}-{task}-{lang}"
    output = folder / f"{prefix}-{attempt}.{lang}"
    if output.exists():
        return
    prompt = "\n\n".join([COMMON, LANG[lang], TASKS[task]])
    if lang == "lua":
        prompt += "\n" + guide
    if attempt == 2:
        prior = folder / f"{prefix}-1.{lang}"
        if not prior.exists():
            return
        results = json.loads((folder / "scores.json").read_text())[prior.name]
        if not results["errors"]:
            return
        prompt += (
            "\nPrevious submission:\n"
            + prior.read_text()
            + "\nFailed case categories: "
            + json.dumps(results["errors"])
            + "\nReturn corrected source only."
        )
    with tempfile.TemporaryDirectory() as work:
        answer = Path(work) / "answer"
        start = time.monotonic()
        proc = subprocess.run(
            [
                "codex",
                "exec",
                "--ephemeral",
                "--ignore-user-config",
                "--no-read-memories",
                "--no-subagents",
                "--web-search",
                "disabled",
                "--skip-git-repo-check",
                "-s",
                "read-only",
                "--effort",
                "medium",
                "-m",
                model,
                "--json",
                "-o",
                answer,
                "-",
            ],
            input=prompt,
            text=True,
            cwd=work,
            capture_output=True,
            timeout=420,
        )
        events = [
            json.loads(line)
            for line in proc.stdout.splitlines()
            if line.startswith("{")
        ]
        if proc.returncode or not answer.exists():
            print(
                prefix,
                proc.stderr[-180:],
                [e.get("message") for e in events if e.get("type") == "error"][-1:],
                flush=True,
            )
            return
        if {e["item"]["type"] for e in events if "item" in e} - {
            "agent_message",
            "reasoning",
        }:
            print(
                "Excluded",
                prefix,
                sorted({e["item"]["type"] for e in events if "item" in e}),
                flush=True,
            )
            return
        raw = answer.read_text()
        match = re.fullmatch(r"\s*```\w*\s*\n(.*?)\n```\s*", raw, re.S)
        meta = {
            "seconds": round(time.monotonic() - start, 2),
            "usage": [e["usage"] for e in events if e.get("usage")],
            "prompt": prompt,
            "raw": raw,
        }
        output.with_suffix(".json").write_text(json.dumps(meta))
        output.write_text((match.group(1) if match else raw).strip() + "\n")
        print(output.name, meta["seconds"], meta["usage"], flush=True)


if __name__ == "__main__":
    folder = Path(sys.argv[1]).resolve()
    folder.mkdir(exist_ok=True)
    guide = subprocess.check_output([sys.argv[2], "guide"], text=True)
    attempt = int(sys.argv[3])
    if attempt not in (1, 2):
        raise ValueError("At most one repair")
    jobs = [
        (m, t, l, attempt)
        for t in TASKS
        for l in LANG
        for m in ["gpt-6-luna", "gpt-6.2-sol"]
    ]
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(generate, jobs))
