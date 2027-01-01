"""Exercise the release decision using synthetic records, independently of model access."""

import unittest
from cohort import scores, TASKS, TARGETS


def ledger():
    return [
        dict(
            model=model,
            task=task,
            trial=str(i),
            attempt=1,
            whole_pass="True",
            cases=count,
            passed=count,
            false_success=0,
            source=f"trials/{model}/{task}-{i}/a1.lua",
            candidate=f"{task}-{model}-{i}.lua",
        )
        for model in TARGETS
        for task, count in TASKS.items()
        for i in range(1, 11)
    ]


class LedgerTests(unittest.TestCase):
    def test_repair_does_not_erase_false_success(self):
        rows = ledger()
        first = rows[0]
        rows.insert(
            1,
            dict(first, attempt=2, source=first["source"].replace("a1.lua", "a2.lua")),
        )
        first.update(
            whole_pass="False", passed=first["cases"] - 1, false_success=1, candidate=""
        )
        self.assertEqual(scores(rows), ({"gpt-6-luna": 99, "gpt-6.2-sol": 100}, 200, 1))

    def test_invalid_cohorts(self):
        rows = ledger()
        first = rows[0]
        for invalid in (
            rows[1:],  # omitted trial
            rows + [first],  # duplicate
            [dict(first, attempt=2), *rows[1:]],  # missing first attempt
            [dict(first, false_success=1), *rows[1:]],  # incompatible with whole pass
            [dict(first, candidate="../other.lua"), *rows[1:]],
            [
                dict(first, passed=0, whole_pass="False", candidate=""),
                *rows[1:],
            ],  # missing repair
        ):
            with self.assertRaises(AssertionError):
                scores(invalid)


if __name__ == "__main__":
    unittest.main()
