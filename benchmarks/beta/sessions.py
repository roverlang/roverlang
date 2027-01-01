"""Each generation starts an ephemeral Codex process in a fresh empty directory."""

from pathlib import Path
import concurrent.futures, json, re, subprocess, sys, tempfile, time

root = Path(__file__).resolve().parent
domains = dict(
    dispatch=["sqlite"],
    triage=["http"],
    reconcile=["csv", "fs.read"],
    release=["fs", "path", "hash"],
    retention=["time"],
)
rc4 = "--rc4" in sys.argv[3:]
if rc4:
    domains.update(
        outages=["time"],
        rollout=[],
        duplicates=["hash", "fs.glob", "path.join"],
        quotas=[],
        latency=["csv", "fs.read"],
    )
exe = str(Path(sys.argv[2]).resolve(strict=True))


def describe(*args):
    return subprocess.check_output([exe, *args], text=True, encoding="utf-8")


version = describe("--version").split()[1]
guide = describe("guide")
if rc4:
    if version != "1.0.0-rc.4":
        raise ValueError("Expected RC4")
    guide += "\nKeep built-in names free. Use relative_path in file loops and hash.sha256(path.join({root,relative_path})). To validate unsigned digits, use text:match('^%d+$') or regex.is_match('^[0-9]+$', text)."

schemas = {
    name: describe("api", name, "--json")
    for name in ["json", *(n for group in domains.values() for n in group)]
}
models = ["gpt-6-luna", "gpt-6.2-sol"]


def generate(job):
    model, task, sample, attempt = job
    d = Path("trials") / model / f"{task}-{sample}"
    d.mkdir(exist_ok=True, parents=True)
    target = d / f"a{attempt}.lua"
    if target.exists():
        return
    prompt = "\n\n".join(
        [
            (root / "prompt.md").read_text(encoding="utf-8").replace("0.9.5", version),
            guide,
            *(schemas[n] for n in domains[task]),
            schemas["json"],
            (root / "briefs" / (task + ".md")).read_text(encoding="utf-8"),
        ]
    )
    if attempt > 1:
        last = d / f"a{attempt - 1}"
        if not last.with_suffix(".lua").exists():
            return
        report = json.loads(last.with_suffix(".json").read_text(encoding="utf-8"))
        errors = [(x["case"], x["issues"]) for x in report["cases"] if not x["passed"]]
        if not errors:
            return
        prompt += (
            "\n\nPrevious submission:\n"
            + last.with_suffix(".lua").read_text(encoding="utf-8")
            + "\nFailed cases and categories: "
            + json.dumps(errors)
            + ". Return the complete corrected Lua source only."
        )
        if "--diagnostics" in sys.argv[3:]:
            # Keep richer feedback a separate experimental condition.
            hints = [x["diagnostic"] for x in report["cases"] if "diagnostic" in x]
            check = subprocess.run(
                [exe, "check", last.with_suffix(".lua"), "--json"],
                capture_output=True,
                timeout=10,
            )
            parsed = json.loads(check.stdout)
            if rc4:
                hints.extend(parsed.get("result", {}).get("warnings", []))
            error = parsed.get("error")
            if error:
                hints.append(
                    {k: error[k] for k in ("code", "line", "suggestion") if k in error}
                )
            prompt += "\nDiagnostics: " + json.dumps(hints)
    prompt += (
        "\n\nUse only this message. Do not call tools. Return plain Lua source only."
    )
    with tempfile.TemporaryDirectory() as work:
        output = Path(work) / "answer.txt"
        args = [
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
            str(output),
            "-",
        ]
        start = time.monotonic()
        result = subprocess.run(
            args,
            cwd=work,
            input=prompt,
            text=True,
            capture_output=True,
            encoding="utf-8",
            timeout=420,
        )
        elapsed = round(time.monotonic() - start, 2)
        events = [
            json.loads(line)
            for line in result.stdout.splitlines()
            if line.startswith("{")
        ]
        if result.returncode or not output.exists():
            print(
                job,
                result.stderr[-450:],
                [e.get("message") for e in events if e.get("type") == "error"][-1:],
                flush=True,
            )
            return
        items = {e["item"]["type"] for e in events if "item" in e}
        if items - {"agent_message", "reasoning"}:
            print("Excluded", job, items, flush=True)
            return
        raw = output.read_text(encoding="utf-8")
    code = re.fullmatch(r"\s*```(?:lua)?\s*\n(.*?)\n```\s*", raw, re.S | re.I)
    metadata = dict(
        model=model,
        rover=version,
        diagnostics="--diagnostics" in sys.argv[3:],
        seconds=elapsed,
        items=sorted(items),
        usage=[e["usage"] for e in events if e.get("usage")],
        prompt=prompt,
        answer=raw,
    )
    (d / f"model{attempt}.json").write_text(json.dumps(metadata, indent=2))
    target.write_bytes(((code.group(1) if code else raw).strip() + "\n").encode())
    print(target, elapsed, items, flush=True)


assert sys.argv[1] in ("1", "2", "3")
jobs = [
    (m, t, i, int(sys.argv[1]))
    for i in range(1, 11 if rc4 else 6)
    for t in domains
    for m in models
]
# Run the diagnostic follow-up in its own empty directory. Keep these
# first attempts out of the full cohort, even when the prompts overlap.
if "--follow-up" in sys.argv[3:]:
    if sys.argv[1] != "1":
        raise ValueError("Follow-up measures initial generations only")
    guide += "\n" + (root / "patterns.md").read_text(encoding="utf-8")
    jobs = [
        job
        for job in jobs
        if job[0] == "gpt-6-luna" and job[1] in {"release", "reconcile"}
    ]
with concurrent.futures.ThreadPoolExecutor(6 if rc4 else 4) as pool:
    list(pool.map(generate, jobs))
