# 1.0.0-rc.4 · Agent reliability

Build from source for evaluation. This candidate keeps the [v1 operation contract](compatibility.md), Lua calling conventions, authority model and exit statuses. No schema migration is required. The [cookbook](cookbook.md) shows how to discover an operation, run with narrow grants and recover from common mistakes.

## Changes for clients

- Use `api --compact` for signatures, then request the complete JSON descriptor of an operation before calling it. Discovery respects `--allow-op`. On the evaluation build, OpenAI o200k_base counts 290 tokens for compact discovery, 1,097 for ordinary text, 9,415 for JSON and 1,924 for the offline guide. These counts exclude prompt wrappers.
- Clients reading `check FILE --json` can display the optional warnings described in the [specification](specification.md). A warning never grants authority or changes execution. Existing clients can ignore it. Audit mode suppresses advisory metadata.
- See [RC3](rc3.md) for existing scripts. Retain the verified RC3 binary for rollback. CI builds that revision from a pinned commit, replaces it with RC4, exercises packaged workflows and restores the original bytes with disposable signing keys.

## Qualification

**Hold for reliability.** Luna passed 90/100 on the first attempt and Sol 100/100. Completion reached 200/200 within three attempts. The zero-false-success requirement failed with 15 cases across eight submissions, including one repair. The promotion check remains red even when accepted replay is green.

The [benchmark protocol and ledger](../benchmarks/beta/README.md) cover ten workflows with ten trials per model per workflow. Only the five returning workflows overlap the RC3 design. The prompt, guidance and task distribution changed, so overall rates cannot isolate a runtime effect. Passing a finite fixture set cannot establish correctness on arbitrary inputs.

| Requirement | Verification |
| --- | --- |
| Luna ≥85/100 and Sol ≥95/100 first pass, ≥196/200 within three attempts, zero false successes | `python3 benchmarks/beta/cohort.py` |
| All accepted source hashes and every control on six native targets | `python3 benchmarks/beta/replay.py` on Linux, macOS and Windows, x86-64 and ARM64 |
| Unchanged descriptors and permission boundaries | `python3 scripts/contract.py`, Rust integration tests and `python3 scripts/hardening.py` |
| Median startup below 20 ms, idle memory and executable each below 15 MiB | Native `ROVERBENCH` records compared with [RC3](https://github.com/roverlang/roverlang/actions/runs/53184176342) |
| Package integrity and reversibility | Native notice, upgrade, tamper and rollback checks per [maintainer checklist](../AGENTS.md) |

Use the CI run for the exact revision under review. The [production signing identity](signing.md) remains unprovisioned. Passing the candidate gates does not authorize distribution.
