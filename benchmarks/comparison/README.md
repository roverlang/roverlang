# RC3 automation comparison

Run fresh Luna and Sol Codex sessions, one per language and task. Each receives only its language instructions and the same task brief. Roverlang also receives its built-in guide. Use the same fixture bytes and JSON oracle in all four environments. Allow one feedback round using failed case categories. Keep failed attempts. Count an incorrect successful exit as a false success. Separate first-attempt and repaired completion, model usage and end-to-end subprocess latency including startup.

Use a disposable test host. Generation never executes submissions. Review generated source before running it with synthetic data and no credentials. Runtime permissions differ across languages. This small, paired trial is descriptive. It cannot establish general superiority or replace the larger [Roverlang-only study](../beta/README.md).

## Results on 1.0.0-rc.3

Two models each received stock reconciliation, incident aggregation and binary manifest verification. Each program faced seven to nine cases. Passing requires every case including malformed inputs. For manifest checks the two files include non-text bytes and an empty file. The reference checks expected JSON types, case-sensitive ordering, unchanged input bytes and failure status. JSON numbers compare by value. Equivalent integer and decimal spellings are accepted. Generic nonzero exits can satisfy refusal cases.

| Environment | First / 6 | After repair / 6 | Incorrect success exits | Input tokens | Output tokens | Median case ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Roverlang | 6 | 6 | 0 | 78,796 | 2,468 | 11.38 |
| Python | 6 | 6 | 0 | 67,438 | 1,812 | 26.69 |
| Bash | 4 | 5 | 0 | 88,346 | 4,187 | 18.96 |
| PowerShell | 4 | 5 | 1 | 88,820 | 5,650 | 1,403.36 |

Sol passed all twelve first attempts. Luna's Bash stock repair and PowerShell sorting repair passed. Both Luna manifest repairs still failed at least one valid case. The incorrect success was the original PowerShell ordering of case-distinct service names. The [attempt log](attempts.csv) includes unsuccessful programs by digest, source generation time, failure categories and per-case timing.

Measured locally on macOS ARM64 with Python 3.13.15, Bash 5.3.15 with jq 1.7.1 and shasum, and PowerShell 7.7.1. Bash was allowed external helpers. PowerShell started without a profile and with a fresh home per case. PowerShell was staged separately for this measurement. Medians include process launch, parsing and output for every case of wholly passing programs, including refusal cases. This mixes different case sets and includes host contention. Token counts are CLI-reported totals across eligible first and repair attempts including context and cached inputs. One initial session with unexpected tool activity was excluded and replaced before scoring. The table excludes that session. Python used the fewest model tokens here. The timing observations cannot isolate interpreter overhead.

## Reproduction

From the repository root, set B to the absolute path of benchmarks/comparison, R to the RC3 executable, P to pwsh, and D to a new temporary directory outside the repository. Generation consumes model usage. Inspect each new batch before grading. Use an isolated macOS host with no secrets and the indicated runtimes. The grader is a measurement tool, not an isolation boundary. The exact generator prompts live in generate.py. Preserve model raw outputs outside Git.

```sh
python3 "$B/generate.py" "$D" "$R" 1
# Inspect every source before running the grader.
python3 "$B/grade.py" "$D" "$R" "$P" --reviewed
python3 "$B/generate.py" "$D" "$R" 2
# Inspect repairs before proceeding.
python3 "$B/grade.py" "$D" "$R" "$P" --reviewed
python3 "$B/report.py" "$D"
```

For offline verification after the release build, run `python3 benchmarks/comparison/replay.py`. It checks SHA-256 against the retained log before running each of the six accepted Lua programs with just a read grant. Only this replay runs in native CI.
