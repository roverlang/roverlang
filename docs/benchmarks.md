# RoverBench

Can an agent complete a portable automation task reliably, with less setup and repair work? The v0.8 baseline measures portability of fixed implementations and the cost of running Roverlang. See the [Codex agent trials](../benchmarks/beta/README.md) for generation and repairs and the [advanced fixtures](../benchmarks/advanced/README.md) for service and recovery scenarios.

## Build the suite

Start with the first five tasks. Expand toward 30 representative tasks as modules land. Each fixture needs a task description, starting files, allowed effects, timeout, expected outputs and an independent checker. Include at least one failure case per family.

| Task | Check independently |
| --- | --- |
| Read a UTF-8 file with spaces in its path | Exact contents, including trailing newline |
| Update one JSON field | Intended value changed and unrelated fields preserved |
| Inventory a directory | Stable ordering, hidden entries and no writes outside the output directory |
| Report a child process failure | Literal arguments, stderr and actual exit code 7 |
| Handle a missing input | Clear failure and no destination created |
| Download and verify an archive | Local server, correct bytes, rejected corrupt input |
| Rename matching files | No collisions or unrelated changes |
| Transform CSV into a report | Quoted fields and Unicode survive |
| Detect duplicate files | Group by content with deterministic output |
| Stage a release | Exact manifest, permissions and archive contents |

## Reproduce the v0.8 baseline

From the repository root, build the release executable and run the [harness](../scripts/roverbench.py) with Python 3.

```sh
cargo build --locked --release
python3 scripts/roverbench.py
```

The first five rows above are the task descriptions. Each [source](../benchmarks/tasks/rover.lua) selects one case via `BENCH_TASK`. The comparison programs use [Python](../benchmarks/tasks/python.py), [Bash](../benchmarks/tasks/bash.sh), [PowerShell](../benchmarks/tasks/powershell.ps1) and [Deno](../benchmarks/tasks/deno.ts). The harness runs only installed tools and checks for `jq` for the Bash JSON trial. No runtime packages are installed. Python also supplies the deterministic child executable for all five implementations in the process trial.

Each trial has a fresh working directory, filtered environment, 15-second timeout and one attempt. Only `out` may be added. The harness compares the full working tree by name and file contents before and after each trial. It does not monitor transient changes or writes elsewhere. No task needs network access. Roverlang receives write access to the working directory, access to `BENCH_TASK` and read access to `input`. For the child case, replace the read grant with `BENCH_PY` access and execution of that exact interpreter. Other runtimes use their native access models.

- Copy `input/hello world.txt` with its Unicode character and both final line feeds intact.
- Change `build` from 1 to 7 in `input/config.json`. Compare parsed JSON including the nested array, null and string ID.
- List `.hidden`, `a file` and `z` in ordinal order with LF terminators.
- Pass `two words` and `$(literal)` literally. The child exits 9 for wrong arguments. Expect `7:expected failure` followed by LF.
- Omit the input file. Require a nonzero exit, a missing-file diagnostic and no output or other change.

Each `ROVERBENCH` JSON record includes source digests, availability, runtime versions, trial outcomes and raw timing samples. A zero exit with unmet checks counts as a false success. No model was prompted during replay, so generation tokens, repairs and agent success rates are unmeasured. Use the protocol below for that separate experiment.

## Baseline results

[CI replay](https://github.com/roverlang/roverlang/actions/runs/53009153721) at `7643d67`. Follow each platform link for raw samples and runtime versions.

| Platform | Roverlang | Python | Bash + jq | PowerShell | Deno | First / median / p95 (ms) | Binary (MiB) | Idle (MiB) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [Linux x86-64](../benchmarks/results/v0.8/linux.json) | 5/5 | 5/5 | 5/5 | 5/5 | unavailable | 2.833 / 2.487 / 4.304 | 11.02 | 7.70 |
| [macOS arm64](../benchmarks/results/v0.8/macos.json) | 5/5 | 5/5 | 5/5 | 5/5 | unavailable | 4.349 / 4.045 / 4.731 | 8.94 | 5.08 |
| [Windows x86-64](../benchmarks/results/v0.8/windows.json) | 5/5 | 5/5 | 5/5 | 5/5 | unavailable | 8.780 / 6.776 / 8.556 | 9.62 | 5.49 |

All 60 eligible trials passed with zero false successes. Deno was absent from PATH for all 15 potential trials. Git converted newlines on Windows. The five recorded Windows hashes match the committed sources with LF converted to CRLF. Subsequent checkouts pin the fixtures to LF for byte-level comparison.

Timing includes spawning `roverlang eval ""` and waiting for exit. The first sample follows other CI steps, so caches may already be warm. The median and nearest-rank p95 use 100 further launches. Idle memory is one sample after MCP initialization and tool discovery, using `ps` RSS on Unix and the process working set on Windows. The macOS release guide measured 1,330 tokens with `tiktoken` 0.14.0 and `cl100k_base`. These observations meet the size, median startup, idle memory and guide targets on the measured hosts. They do not measure an agent's ability to generate working programs.

## Agent trial protocol

1. Compare Roverlang, Python, Bash, PowerShell and Deno. Record the runtime versions, OS, CPU, model, prompt, tool availability and allowed resources. Give equivalent tasks and comparable access to built-in help.
2. Separate clean-machine setup from runtime-only trials. Record unavailable tools explicitly. Do not silently substitute a different shell or install packages into another trial's workspace.
3. Use disposable fixtures, no personal data, no production credentials and local network fixtures. Reset state between runs. Repeat trials across models and report sample sizes.
4. Allow up to three attempts with the same feedback budget. Verify outputs and side effects even after exit 0. A false success is a reported success with an unmet postcondition.
5. Replay the exact accepted source without edits on each target. Record setup commands, package installs, tokens, elapsed time, retries and failures. Separate platform limitations from generation errors.

## Agent readiness targets

For the original five Roverlang workflows and the [expanded ten-workflow RC4 evaluation](../benchmarks/beta/README.md), target at least 95% first-attempt completion for Sol and 85% for Luna. Across both models target at least 98% completion within three attempts. Require zero false successes, unchanged replay on all six native targets and executable guide examples for every module. These are engineering goals. A 25-trial sample per model does not establish a population success rate.

## Initial targets

| Metric | Proposed target | Method |
| --- | --- | --- |
| First attempt | ≥80% | Passed independent checks on attempt one / all eligible trials |
| Within three attempts | ≥95% | Passed by attempt three / all eligible trials |
| False successes | 0 | Count cases and preserve regression fixtures |
| Portability | 100% | Share of designated portable scripts passing unchanged on all supported targets |
| Additional runtime package installs | 0 | Count per task after providing the runtime |
| Median startup | <20 ms | Time an empty script from process spawn to exit. Report first run separately and median and p95 of 100 repeats per platform |
| Full executable | <15 MiB | Stripped, uncompressed release binary, per target |
| Idle memory | <15 MiB | Record resident memory of an initialized idle state and platform measurement method |
| Agent guide | <3,000 tokens | Count the emitted guide with a named tokenizer |

Preserve raw trial data and aggregate by runtime, OS and model. Report unsupported cases and exclusions alongside the denominator. Treat thresholds as engineering goals. Do not claim a comparative advantage from a single demonstration.
