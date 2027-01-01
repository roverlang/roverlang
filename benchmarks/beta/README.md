# Agent benchmark

Run `python3 benchmarks/beta/replay.py` after a release build. This runs the ten controls and every accepted submission against disposable fixtures with an empty PATH. It verifies the source hashes in [baseline.csv](baseline.csv), [candidate.csv](candidate.csv), [rc3.csv](rc3.csv) and [rc4.csv](rc4.csv). Each task requires every case to pass in one script. A generic Lua failure can satisfy some refusal cases, so individual case totals are not the measure of completion.

See the [RC4 results and reproduction steps](#rc4-generation-and-repair) for the expanded protocol.

## Generate a separate five-workflow cohort

Use Python 3.10+, a signed-in Codex CLI supporting the requested models, and a fresh private directory **outside** this repository. Set B to the absolute path of this directory containing sessions.py and R to an absolute release binary. The following commands consume account usage. Repeat the first two commands with 2 and 3, then verify. Review each batch before executing it. New generations are manual only.

```sh
python3 "$B/sessions.py" 1 "$R"
python3 "$B/grade.py" "$R" 1
# After rounds two and three
python3 "$B/verify.py" "$R"
```

Every attempt uses a new ephemeral read-only session with web search, memory and subagents disabled. Sessions receive the common prompt, guide, selected schemas and brief. Repairs add the immediately preceding source and named failure categories. Outputs with tool activity are rejected. Only outer whitespace and one enclosing Markdown fence are removed. A new cohort must use a new directory. Keep raw transcripts outside Git. Only promote reviewed, successful source with its hash and scores. No production endpoints, credentials or runtime packages are needed for replay.

## Baseline on Roverlang 0.9.5

Codex CLI 0.180.0, medium reasoning, macOS arm64, five trials per cell. Dispatch and triage reuse the prior pilot. Reconciliation, release and retention used fresh sessions on the same runtime. No extra runtime installations.

| Model | Dispatch | Triage | Reconcile | Release | Retention | First | Within three |
| --- | --- | --- | --- | --- | --- | --- | --- |
| gpt-6-luna | 4 | 3 | 5 | 1 | 5 | 18/25 | 21/25 |
| gpt-6.2-sol | 5 | 5 | 5 | 5 | 5 | 25/25 | 25/25 |

Task columns show first attempts. Three Luna release repairs succeeded. Recurring mistakes included rejecting port numbers, assuming rover.sqlite and treating filenames as digests. All 61 scripts compiled. There were zero false successes in 282 cases. The 92% combined completion rate misses the proposed 98% goal. Luna also misses its 85% first-try target. Sol clears 95% here. The sample is small and includes only Roverlang.

For a separate feedback experiment, append `--diagnostics` to sessions.py in rounds 2 and 3. This adds sanitized runtime codes and locations plus preflight suggestions. Do not mix this condition into the original baseline.

## Candidate on Roverlang 0.13.0

New independent sessions used the updated guide on the same host with the same model identifiers and medium effort. The two repair rounds included sanitized diagnostics. The first-attempt table and [full attempt log](candidate.csv) include every eligible run.

| Model | Dispatch | Triage | Reconcile | Release | Retention | First | Within three |
| --- | --- | --- | --- | --- | --- | --- | --- |
| gpt-6-luna | 4 | 2 | 5 | 4 | 5 | 20/25 | 25/25 |
| gpt-6.2-sol | 5 | 5 | 5 | 5 | 5 | 25/25 | 25/25 |

Four Luna failures recovered at attempt two and the final one at attempt three. All 56 scripts passed preflight. There were zero false successes in 260 cases. Sol met its first-attempt target and the aggregate completion goal was met. Luna finished at 80%, below 85%. Three scripts rejected a loopback port, one used the example port literally. Another staged a replay response and then threw an error. Revisit origin guidance and explain that rover.result does not terminate execution.

Generation was stochastic. The guide and feedback both changed, so the improvement cannot be attributed to either change alone. The higher completion rate does not establish safety for unattended operations or extrapolate to the five advanced examples.

## RC3 generation, repair and follow-up

The [main trial](rc3.csv) used the same five-by-five protocol as 0.13.0 with sanitized repair feedback. Generation ran on macOS ARM64 at 0cdec46. At most three attempts were allowed. No third attempt was needed. All 56 submissions passed preflight, including six that failed at runtime.

| Model | Dispatch | Triage | Reconcile | Release | Retention | First | After repair |
| --- | --- | --- | --- | --- | --- | --- | --- |
| gpt-6-luna | 5 | 5 | 3 | 1 | 5 | 19/25 | 25/25 |
| gpt-6.2-sol | 5 | 5 | 5 | 5 | 5 | 25/25 | 25/25 |

Sol met the 95% first-attempt target. Luna missed 85% with 76%. Combined completion reached 100% against a 98% target. No false successes were observed across 254 cases. The unexpected results were 12 failures on valid inputs. The 50 accepted sources are replayed unchanged alongside 96 prior submissions and five controls. Test data are synthetic. Preflight cannot predict dynamic Lua values.

Four Luna submissions used a local named path while calling path.join. Two passed Lua percent escapes to the regular-expression module. The revised runtime offers a conditional hint for a nil join call. See [field notes](patterns.md) for executable examples of both patterns. Keep existing API names and error codes.

For the [separate follow-up](follow-up.csv), run the first generation command with --follow-up in another empty directory, then grade round 1. This condition appends the field notes to the revised guide. Five new Luna attempts per affected task all passed, covering 40 cases. The notes contain directly relevant examples. This was a targeted check at b0fd12d, not a second full trial. Preserve the 76% primary result until an independent full cohort is evaluated.

The [four-language comparison](../comparison/README.md) uses different tasks and a separate scoring protocol.

## RC4 generation and repair

**Promotion blocked.** Both first-attempt targets and the combined completion target passed. The zero-false-success requirement failed. The [attempt ledger](rc4.csv) counts 15 cases where a program exited successfully with the wrong result or accepted invalid data. They occurred in eight submissions across seven trials. All 211 submissions passed preflight. Preflight cannot validate a workflow's intended result.

| Workflow | Luna first / 10 | Sol first / 10 | False successes including repairs |
| --- | ---: | ---: | ---: |
| Dispatch | 10 | 10 | 0 |
| Triage | 10 | 10 | 0 |
| Reconcile | 10 | 10 | 0 |
| Release | 9 | 10 | 0 |
| Retention | 8 | 10 | 2 |
| Outages | 9 | 10 | 2 |
| Rollout | 8 | 10 | 5 |
| Duplicates | 9 | 10 | 0 |
| Quotas | 7 | 10 | 6 |
| Latency | 10 | 10 | 0 |
| **First attempts** | **90/100** | **100/100** | **15 across all rounds** |

Luna completed 47/50 returning tasks and 43/50 new tasks on the first attempt. Sol completed 50/50 in both groups. Nine Luna trials recovered on attempt two and the remaining outage trial on attempt three. Both models completed all 100 trials within budget. The 1,099 case invocations included 1,040 first-attempt cases and 59 repair cases. Four failures returned nonzero on valid inputs. Fourteen false successes came from initial submissions and one from a repair. No failed attempt was replaced in the ledger.

| Model | Calls | Median initial seconds | Input tokens | Output tokens | Cases passed |
| --- | ---: | ---: | ---: | ---: | ---: |
| gpt-6-luna | 111 | 12.50 | 1,510,621 | 60,444 | 560/579 |
| gpt-6.2-sol | 100 | 28.85 | 1,567,629 | 123,316 | 520/520 |

Token totals use CLI usage across attempts, including cached inputs. Elapsed time includes CLI overhead and shared host load. These measurements do not establish deployment latency, cost or performance on an unseen workload.

### Failure analysis

Ten incorrect successes encoded an empty list as an object. Five came from a deployment planner that consumed workflow parameters in place of the named job file. One wrong input channel can affect several cases, including refusals. The other failures used workflow parameters for a manifest, counted string keys with the Lua length operator or expanded both results of `gsub` in a call to `table.insert`. Isolated local edits to copies of all ten initial failures confirmed those explanations. No diagnostic edits entered the scored cohort. See [worked examples](../../docs/cookbook.md).

A follow-up should check output types and required data sources independently, including empty reports and nonempty files with empty workflow parameters. Repeat against fresh tasks. Keep this score visible when reporting later results.

### Protocol and reproduction

Generation used Codex CLI 0.180.0 on macOS ARM64, medium effort, six concurrent workers, no tool use and separate ephemeral sessions. [Frozen revision](https://github.com/roverlang/roverlang/commit/049fbbece21a994cfd17886eea9364e12a147f0b) contains the guide, operation descriptors, generation prompts, briefs and fixtures. Five new briefs cover downtime, deployment dependencies, duplicate files, storage quotas and latency. Each session received the guide, a short reminder about names and patterns, selected schemas, the common instructions and one brief. Hidden cases and controls were withheld from generation. The fixtures are now public for replay. Future runs against them measure repeatability.

The grader checks exact JSON, exit status, filesystem changes and applicable database state or HTTP sequence. Any case with exit zero and failed checks counts as a false success, even on a later repaired trial. A controlled refusal alone cannot prove the correct reason for rejection. Trials pass only when all cases pass on one submission. Repairs include only the last submission, failing case names, categories and sanitized diagnostics. Ten trials per model per task give descriptive rates with limited precision. Only the original five task names overlap RC3, and guidance changed.

For offline verification use `python3 benchmarks/beta/replay.py` with a release build. It checks hashes for 146 earlier submissions and 200 RC4 submissions, then runs them alongside ten controls. Run `python3 benchmarks/beta/cohort.py` for the separate promotion decision. It exits nonzero on this ledger by design.

For new generations use the setup above in a new private directory. Review each batch before grading. Never mix cohorts. These commands consume model usage.

```sh
python3 "$B/sessions.py" 1 "$R" --rc4 --diagnostics
python3 "$B/grade.py" "$R" 1
# Repeat both commands with 2 and then 3 for remaining failures only.
python3 "$B/verify.py" "$R" --rc4
```
