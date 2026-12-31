# RoverBench

**Question:** Can an agent complete a portable automation task reliably, with less setup and repair work? This is a proposed evaluation plan. No comparative results have been collected.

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

## Protocol

1. Compare Roverlang, Python, Bash, PowerShell and Deno. Record the runtime versions, OS, CPU, model, prompt, tool availability and allowed resources. Give equivalent tasks and comparable access to built-in help.
2. Separate clean-machine setup from runtime-only trials. Record unavailable tools explicitly. Do not silently substitute a different shell or install packages into another trial's workspace.
3. Use disposable fixtures, no personal data, no production credentials and local network fixtures. Reset state between runs. Repeat trials across models and report sample sizes.
4. Allow up to three attempts with the same feedback budget. Verify outputs and side effects even after exit 0. A false success is a reported success with an unmet postcondition.
5. Replay the exact accepted source without edits on each target. Record setup commands, package installs, tokens, elapsed time, retries and failures. Separate platform limitations from generation errors.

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
