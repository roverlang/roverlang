# Hardening acceptance record

Candidate `0.9.0-rc.1`. See the [operating guidance and residual risks](hardening.md), [design decision](decisions/0010-hardening.md) and [script budgets](specification.md#script-budgets).

## Exit criteria

| Requirement | Evidence |
| --- | --- |
| Policy boundaries | [Registry](../tests/catalog.rs), [filesystem](../tests/tree.rs), [HTTP](../tests/http.rs), [database](../tests/sqlite.rs) and [MCP](../tests/mcp.rs) fixtures cover denied access, links, literal grants, redirect checks, independent database permissions and caller attempts to broaden authority |
| Budgets | [Release checks](../scripts/hardening.py) bound each probe externally. Infinite loops on the main thread and in a coroutine, a caught hook error followed by a write, excessive heap or print output, excess callbacks, repeated references and oversized source all fail. A [deadline test](../src/permissions.rs) checks that the host can only shorten local timeouts |
| Cancellation | [Stdio client](../tests/mcp.rs) fills 16 slots, observes queue rejection, pings a running server, cancels queued and running work and confirms lock release, absent files and successful reuse |
| Redaction | [Synthetic markers](../scripts/hardening.py) exercise environment results, paths, custom Lua errors, rejected fields and values, HTTP headers, query strings, SQL and process arguments. Live child output is refused in audit mode. Authorized results remain available on stdout |
| Process assumptions | [Child fixture](../tests/fixtures/process_child.rs) verifies a cleared environment, EOF on stdin and access to a working-directory file without a Roverlang read grant. [Process tests](../tests/process.rs) also verify timeout cleanup and independent stream limits |
| Dry runs | [Release checks](../scripts/hardening.py) compare directory snapshots across all four supported operations, including overwrite. Verify missing sources, existing destinations, bad arguments, absent grants, traversal, unsupported operations and a real write as a positive control |
| Deployment | Each job builds and runs the release binary, checks standalone deployment and runs the hardening probes and RoverBench. Linux also checks isolated SQLite |

## Candidate measurements

[CI run for f2e37a7](https://github.com/roverlang/roverlang/actions/runs/53014878585) passed on all three hosted targets. These are [fixed-source replays](benchmarks.md) with one attempt per task and zero Roverlang false successes.

| Runner | Binary MiB | Median startup ms | Idle MCP MiB | Passed |
| --- | ---: | ---: | ---: | ---: |
| Linux x86-64 | 11.04 | 2.410 | 7.32 | 5/5 |
| macOS arm64 | 8.96 | 6.283 | 5.09 | 5/5 |
| Windows x86-64 | 9.65 | 8.686 | 5.50 | 5/5 |

An independent Apple Silicon checkout passed formatting, Clippy with warnings denied, all 47 Rust tests, release execution, standalone verification, the three hardening groups, RoverBench and all eleven README shell examples. A separate local MCP transcript confirmed that a denied path and client name containing a synthetic marker stayed out of stderr. A subsequent call succeeded.

## Remaining scope

The results apply to the listed targets. Additional architectures, minimum OS versions, independently packaged binaries and distribution security remain on the [1.0 checklist](roadmap.md). In-process budgets leave native allocations and some blocking work outside their coverage. OS isolation is necessary for untrusted workloads. The [boundary review](hardening.md#boundary-review) records remaining risks and mitigations.
