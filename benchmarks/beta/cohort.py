"""Validate the public RC4 ledger without access to private model transcripts."""

import csv
from pathlib import Path
import sys

TASKS = {
    "dispatch": 6,
    "triage": 5,
    "reconcile": 4,
    "release": 4,
    "retention": 4,
    "outages": 6,
    "rollout": 6,
    "duplicates": 5,
    "quotas": 6,
    "latency": 6,
}
TARGETS = {"gpt-6-luna": 85, "gpt-6.2-sol": 95}


def scores(rows):
    if not __debug__:
        raise RuntimeError("Ledger validation requires Python assertions")
    # A missing failure or a fourth attempt must never inflate completion.
    matrix = {
        (model, task, str(i)): []
        for model in TARGETS
        for task in TASKS
        for i in range(1, 11)
    }
    for row in rows:
        key = row["model"], row["task"], row["trial"]
        matrix[key].append(row)
    for (model, task, trial), attempts in matrix.items():
        assert 1 <= len(attempts) <= 3, (model, task, trial)
        for number, row in enumerate(attempts, 1):
            assert int(row["attempt"]) == number
            cases, passed, false = map(
                int, (row["cases"], row["passed"], row["false_success"])
            )
            assert (
                cases == TASKS[task]
                and 0 <= passed <= cases
                and 0 <= false <= cases - passed
            )
            assert row["whole_pass"] == str(passed == cases)
            assert row["source"] == f"trials/{model}/{task}-{trial}/a{number}.lua"
            accepted = passed == cases
            assert row["candidate"] == (
                f"{task}-{model}-{trial}.lua" if accepted else ""
            )
            if accepted:
                assert number == len(attempts)
            elif number < 3:
                assert number < len(attempts)
    first = {
        model: sum(
            r["model"] == model and int(r["attempt"]) == 1 and r["whole_pass"] == "True"
            for r in rows
        )
        for model in TARGETS
    }
    final = sum(r["whole_pass"] == "True" for r in rows)
    false = sum(int(r["false_success"]) for r in rows)
    return first, final, false


if __name__ == "__main__":
    with Path(__file__).with_name("rc4.csv").open(newline="", encoding="utf-8") as file:
        first, final, false = scores(list(csv.DictReader(file)))
    print(
        "First attempts per 100",
        first,
        "completed per 200",
        final,
        "false successes",
        false,
    )
    # A failed target blocks promotion. Still replay every accepted script
    # on every platform so qualification evidence remains available.
    if final < 196 or false or any(first[m] < goal for m, goal in TARGETS.items()):
        sys.exit("RC4 agent reliability gate missed")
