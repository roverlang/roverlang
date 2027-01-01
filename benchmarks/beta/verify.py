"""Verify the stored artifacts and tabulate whole workflows, counting repairs once."""

import csv, hashlib, json, statistics, subprocess, sys, re
from pathlib import Path

from cohort import TASKS, scores

rc4 = "--rc4" in sys.argv[2:]
rows = []
for directory in sorted(Path("trials").glob("*/*")):
    model = directory.parent.name
    task, trial = directory.name.split("-")
    passed = False
    attempt = 0
    for attempt, source in enumerate(sorted(directory.glob("a*.lua")), 1):
        assert not passed and source.stem == f"a{attempt}"
        record = json.loads(
            (directory / f"model{attempt}.json").read_text(encoding="utf-8")
        )
        assert record["model"] == model and set(record["items"]) <= {
            "agent_message",
            "reasoning",
        }
        raw = record["answer"]
        match = re.fullmatch(r"\s*```(?:lua)?\s*\n(.*?)\n```\s*", raw, re.S | re.I)
        assert (
            source.read_text(encoding="utf-8")
            == (match.group(1) if match else raw).strip() + "\n"
        )
        report = json.loads(source.with_suffix(".json").read_text(encoding="utf-8"))
        cases = report["cases"]
        assert len(cases) == TASKS[task]
        assert len({x["case"] for x in cases}) == len(cases)
        if rc4:
            assert record["rover"] == "1.0.0-rc.4" and record["diagnostics"]
            assert report["rover"] == "roverlang 1.0.0-rc.4"
            assert all(
                x["false_success"] == (x["exit"] == 0 and not x["passed"])
                for x in cases
            )
        assert all(
            x["source_sha256"] == hashlib.sha256(source.read_bytes()).hexdigest()
            for x in cases
        )
        assert all(x["task"] == task for x in cases)
        assert report["passed"] == sum(x["passed"] for x in cases)
        assert report["false_successes"] == sum(x["false_success"] for x in cases)
        passed = all(x["passed"] for x in cases)
        usage = record["usage"][0]
        rows.append(
            dict(
                model=model,
                task=task,
                trial=trial,
                attempt=attempt,
                whole_pass=passed,
                cases=len(cases),
                passed=report["passed"],
                false_success=report["false_successes"],
                check_ok=subprocess.run(
                    [sys.argv[1], "check", source], capture_output=True
                ).returncode
                == 0,
                seconds=record["seconds"],
                output_tokens=usage["output_tokens"],
                input_tokens=usage["input_tokens"],
                sha256=cases[0]["source_sha256"],
                candidate=f"{task}-{model}-{trial}.lua" if passed else "",
                source=source.as_posix(),
            )
        )
    assert passed or attempt == 3
if rc4:
    print(scores([{k: str(v) for k, v in row.items()} for row in rows]))
with open("attempts.csv", "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=rows[0].keys(), lineterminator="\n")
    w.writeheader()
    w.writerows(rows)
for model in ["gpt-6-luna", "gpt-6.2-sol"]:
    r = [x for x in rows if x["model"] == model]
    initial = [x for x in r if x["attempt"] == 1]
    assert len(initial) == (100 if rc4 else 25)
    for t in list(TASKS)[: 10 if rc4 else 5]:
        assert len([x for x in initial if x["task"] == t]) == (10 if rc4 else 5)
        print(
            model,
            t,
            "first",
            sum(x["whole_pass"] for x in initial if x["task"] == t),
            "final",
            sum(x["whole_pass"] for x in r if x["task"] == t),
        )
    print(
        len(r),
        {
            k: sum(x[k] for x in r)
            for k in ["check_ok", "false_success", "passed", "cases", "output_tokens"]
        },
        "median first seconds",
        statistics.median(x["seconds"] for x in initial),
    )
