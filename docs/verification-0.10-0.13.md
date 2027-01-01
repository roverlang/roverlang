# Agent readiness through 0.13.0

All 24 native milestone jobs passed. Each matrix used Linux, macOS and Windows on x86-64 and ARM64. The [candidate target table](compatibility.md#candidate-targets) identifies the runner images. These are private development builds. We have no minimum OS guarantee or publisher-signed release yet.

## Acceptance record

| Build | Checked behavior | Evidence |
| --- | --- | --- |
| 0.10.0 | Five tasks, two models, five independent trials per task on 0.9.5. Replay all 46 accepted scripts unchanged alongside five controls | [0565203 on six targets](https://github.com/roverlang/roverlang/actions/runs/53060294381), [baseline attempts](../benchmarks/beta/baseline.csv) |
| 0.11.0 | Non-executing Lua checks for globals, function names and arity. Structured locations, repair suggestions and executable examples for all 18 modules | [7ced153 on six targets](https://github.com/roverlang/roverlang/actions/runs/53060519642), [preflight tests](../tests/preflight.rs), [guide verifier](../scripts/guide.py) |
| 0.12.0 | 26 advanced invocations per target covering issue labeling, REST synchronization, verified backup and restore, log reporting and staged deployment with rollback | [cfa2eb4 on six targets](https://github.com/roverlang/roverlang/actions/runs/53060787882), [fixture contracts](../benchmarks/advanced/README.md) |
| 0.13.0 | Shared JSON limits before allocation, recovery after refused MCP input, 24 competing writes per target, bounded preflight and repeated performance measurements | [77e4288 on six targets](https://github.com/roverlang/roverlang/actions/runs/53061796217), [resilience tests](../scripts/resilience.py), [candidate attempts](../benchmarks/beta/candidate.csv) |

For 0.13.0 every job passed formatting, Clippy, 54 Rust tests, standalone verification, the 53-operation API snapshot, eight CLI regressions, hardening, guide, package rehearsal, RoverBench and both workflow suites. The combined replay verified 96 accepted submissions and five controls, 463 case executions per target and 2,778 total. SHA-256 checks protect the accepted program bytes. The separate 26 advanced invocations use authored examples and local fixtures only. No real repository labels or deployments changed.

A fresh local macOS ARM64 checkout also passed the full suite, including an offline upgrade from 0.9.5 and rollback. Package tests used ephemeral signing keys. The guide measured 1,811 tokens with cl100k_base.

## Model results

| Runtime | Luna first | Sol first | Combined within three | False successes |
| --- | --- | --- | --- | --- |
| 0.9.5 | 18/25 | 25/25 | 46/50 | 0 in 282 cases |
| 0.13.0 | 20/25 | 25/25 | 50/50 | 0 in 260 cases |

The [method and breakdown](../benchmarks/beta/README.md) distinguish generation on Apple Silicon from platform replay. There were 61 baseline and 56 candidate attempts. Sol met its 95% first-attempt target. Luna reached 80%, below 85%. Three Luna triage programs rejected valid dynamic ports. Four of the five initial Luna failures recovered on the second attempt and one on the third. The candidate met the 98% combined completion goal. Both documentation and feedback changed, and each cell has only five trials. Include variable-port examples and clarify that staging a result does not end execution in the next evaluation. A generic Lua failure can still satisfy some negative cases. The benchmark does not establish safety for unattended operations.

## Release executable measurements

The median and p95 use 100 warm launches per runner. Idle memory is one initialized MCP sample. All six observed sizes, medians and idle samples met the [engineering targets](benchmarks.md#initial-targets).

| Target and raw samples | Binary MiB | Median ms | p95 ms | Idle MiB |
| --- | ---: | ---: | ---: | ---: |
| [linux-arm64](../benchmarks/results/v0.13.0/linux-arm64.json) | 9.40 | 1.958 | 3.001 | 6.39 |
| [linux-x86_64](../benchmarks/results/v0.13.0/linux-x86_64.json) | 11.00 | 1.501 | 1.870 | 7.98 |
| [macos-arm64](../benchmarks/results/v0.13.0/macos-arm64.json) | 9.04 | 3.581 | 4.299 | 4.89 |
| [macos-x86_64](../benchmarks/results/v0.13.0/macos-x86_64.json) | 10.21 | 12.272 | 14.223 | 3.68 |
| [windows-arm64](../benchmarks/results/v0.13.0/windows-arm64.json) | 8.89 | 11.812 | 13.445 | 8.27 |
| [windows-x86_64](../benchmarks/results/v0.13.0/windows-x86_64.json) | 9.77 | 7.463 | 8.418 | 5.54 |
