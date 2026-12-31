# Readiness checks for 0.9.1 through 0.9.5

## Milestones

| Build | Acceptance evidence |
| --- | --- |
| 0.9.1 | All [eight regression checks](../scripts/regressions.py) now pass. They cover named process and SQLite options, duplicate keys, committed writes with disconnected output, preview conflicts and JSON size and depth limits |
| 0.9.2 | [Catalog tests](../tests/catalog.rs) verify the four preview capabilities and schema-owned field paths. Separate grant and call state retains the cancellation and policy checks. See the [design decision](decisions/0011-readiness.md) |
| 0.9.3 | [Workflow tests](../tests/workflow.rs) cover literal arguments, structured stdin, null and empty arrays, output channels, snapshot semantics and late failures. [Example](../examples/workflow.lua) runs on the release binary |
| 0.9.4 | [Six native jobs](https://github.com/roverlang/roverlang/actions/runs/53022589970) passed the [contract check](../scripts/contract.py) against the same [v1 reference](api-v1.json). See [support and migration](compatibility.md) |
| 0.9.5 | [Six native jobs](https://github.com/roverlang/roverlang/actions/runs/53024563821) passed standalone checks, detached test signatures, tamper rejection, unpacking and [offline workflows](rehearsal.md). Local Apple Silicon also passed upgrade from 0.9.4 and rollback |

On a fresh Apple Silicon checkout the final implementation passed formatting, Clippy, 50 Rust tests, all eight review regressions, hardening, standalone verification, contract, package rehearsal and RoverBench. All twelve README shell examples ran against that checkout. An independent local verifier exercised all 53 tools over MCP with disposable fixtures and checked schemas and result envelopes.

## Measurements from 01b695d

Each row links the raw [fixed-source benchmark](benchmarks.md) data. Roverlang, Bash, Python and PowerShell each passed 30 of 30 eligible trials with zero false successes. Deno was absent on all runners. All six observed Roverlang medians, binary sizes and idle samples met the engineering targets.

| Target | Binary MiB | Median startup ms | Idle MCP MiB |
| --- | ---: | ---: | ---: |
| [Linux x86-64](../benchmarks/results/v0.9.5/linux-x86_64.json) | 10.97 | 1.726 | 8.02 |
| [Linux ARM64](../benchmarks/results/v0.9.5/linux-arm64.json) | 9.33 | 1.867 | 6.44 |
| [macOS Intel](../benchmarks/results/v0.9.5/macos-x86_64.json) | 10.18 | 12.716 | 3.66 |
| [macOS Apple Silicon](../benchmarks/results/v0.9.5/macos-arm64.json) | 9.01 | 3.340 | 4.94 |
| [Windows x86-64](../benchmarks/results/v0.9.5/windows-x86_64.json) | 9.71 | 7.601 | 5.93 |
| [Windows ARM64](../benchmarks/results/v0.9.5/windows-arm64.json) | 8.86 | 11.982 | 8.30 |

## Limits of the evidence

Independent model-generation and repair rates remain open. No production key was used. Hosted configurations leave minimum OS compatibility undetermined. Release packaging still requires publisher identity, third-party notice review, private reporting arrangements and distribution approval.
