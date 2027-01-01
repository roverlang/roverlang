# Operating the 1.0 release candidate

Run trusted scripts and clients. Start a fresh process for each trust boundary. Restrict operations with `--allow-op=NAME`. Prefer `--allow-net-read` for GET and HEAD. Begin with no resource grants, add only required roots or names, and keep executable and database paths outside general write grants. Use a disposable working directory for unfamiliar workflows. An agent that can read a secret and send an HTTP request can transmit the secret. Review combinations of grants as well as each grant in isolation.

## Boundary review

| Boundary | Enforced behavior | Remaining risk and operator action |
| --- | --- | --- |
| Lua | Text source, selected standard libraries, bounded VM heap, periodic instruction checks, callback and print limits | Native libraries, diagnostics and decoded values consume memory outside Lua. A hook is cooperative. Limit process memory and CPU separately when availability matters |
| Files | Pinned directory handles, component checks, refusal of traversal and link following, exclusive creation by default | A writable tree can contain hard links or change during validation. Select private roots without competing untrusted writers. Protect the script source and working directory |
| Processes | Exact program grant, literal argument vector, cleared inherited environment, closed stdin, bounded captured streams, group or job supervision | The child can read files and use the network with the OS user's rights. Executable paths may change. Unix descendants can leave the group. Avoid interpreters or general command runners unless their full authority is intended |
| HTTP | Explicit origins, checked redirects, bounded bodies and timeouts | A permitted origin includes all paths. An unrestricted grant includes every supported method. GET and HEAD can still send data. DNS resolution can change. Restrict outbound access externally if destination addresses matter |
| SQLite | Separate exact-file grants, restricted statements, bound parameters, progress checks and rollback | Database size and lock waits require operational headroom. Keep the database and sidecars in a protected directory |
| Archives | Entry validation, size and entry limits, staged publication | Parser overhead can exceed payload limits. Keep disk and process limits in place |
| MCP | Fixed process grants, serial worker, bounded input queue and cooperative cancellation | Every connected caller shares the process grants. Output backpressure can delay cancellation. Close or supervise a stalled process and inspect state before retrying |

## Audit coverage

Use `--audit` and capture stderr separately from stdout. The [event schema](specification.md#audit-events) contains no caller-provided fields. The release checks use synthetic secrets in values, paths, malformed inputs, SQL, HTTP parameters and child arguments. Audited failure envelopes withhold diagnostic details. A successful structured call may intentionally return sensitive data, including user-supplied paths and environment values. Script output, ordinary diagnostics outside audit mode, shell history, command-line arguments and the client transcript require separate protection. Pass sensitive JSON via `call NAME --json -` using a protected pipe.

The event stream covers completed registry calls. Parsing errors before dispatch, skipped queue entries and interrupted processes can leave no operation event. A closed log sink may lose records. A successful status describes the handler result, even if a child exited with an error. Use independent durable logging if completeness or tamper resistance is required.

## Cancellation and recovery

Cancellation is cooperative. A pending call can lose the race with a completed operation. Reads, DNS, system calls and native parsers may block. A cancelled recursive deletion can leave part of the tree deleted. A remote server may already have applied a request. Inspect local state, query the remote outcome where possible and retry only when safe. Prefer staged replacements and database transactions for related changes.

For untrusted input or strict quotas, run the entire executable under a separate OS identity with restricted filesystem and network access, external limits and a supervisor. Apply the same restrictions to descendants. This review covers the current runtime behavior. The [1.0 checklist](roadmap.md) still requires distribution review, broader target coverage and a private reporting channel.

## Candidate checks

Run `python3 scripts/resilience.py` against a release build for concurrent exclusive creation, oversized value trees, escaped duplicate keys and preflight resource limits. The scanner bounds the number of values before materializing trees. The byte limit still applies independently. The [MCP recovery test](../tests/mcp.rs) sends an over-budget message followed by a valid ping. The [advanced scenarios](../benchmarks/advanced/README.md) check rollback and remote failure handling. The interpreter and these checks provide no OS sandbox. Keep untrusted workflows isolated.
