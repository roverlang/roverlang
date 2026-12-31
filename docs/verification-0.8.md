# MCP and RoverBench acceptance record

Development build `0.8.0-alpha.1` exposes the 53 registered operations through local MCP. See the [contract](specification.md#mcp-over-stdio) and [design decision](decisions/0009-mcp.md).

## Evidence

The [interactive client tests](../tests/mcp.rs) launch the real binary with piped stdin, stdout and stderr. They check the following exit criteria.

| Requirement | Evidence |
| --- | --- |
| Discover and validate | Negotiate the session, compare every name, input schema, output result schema and permission list with the registry. Reject premature calls, unknown tools and invalid parameters |
| Perform a call | Read a path containing Unicode and spaces with a read grant. Check exact line endings and agreement between text and structured results |
| Handle failure | Distinguish invalid arguments, missing files and permission refusals. Recover after malformed JSON and an oversized line containing a valid request in its suffix |
| Enforce process policy | Deny traversal, writes, environment access, SQLite, HTTP and child execution without matching grants. Reject a grant embedded in operation arguments |
| Cancel | Ping while a process tree runs. Cancel a queued write and the running process, verify the grandchild lock is released and no file appears, then call `time.format` in the same session |
| Run RoverBench | Replay five fixtures per OS and inspect the [raw records and results](benchmarks.md#baseline-results) |

## Independent checks

A clean Apple Silicon checkout passed formatting, all 46 tests, Clippy with warnings denied, release hello, standalone checks, all ten README shell blocks and RoverBench. The Python MCP SDK 1.30.0 separately negotiated `2025-11-25` with the macOS release executable, listed 53 tools, formatted the epoch, observed `PERMISSION_DENIED` for `fs.read`, decoded an array containing null and obtained the OS in the same session. The SDK and tokenizer were installed in isolated verifier environments. Neither is required to deploy Roverlang.

[Three-platform CI](https://github.com/roverlang/roverlang/actions/runs/53009153721) ran commit `7643d67` on Linux x86-64, macOS arm64 and Windows x86-64. All jobs passed formatting, Clippy, tests, release execution, standalone verification and the fixture replay. Linux also passed the isolated SQLite check.

## Scope

A client shares the server process's authority. Cancellation can race with completion and cannot undo prior writes. The suite demonstrates cooperative interruption of a managed process tree and queued work. It does not establish a hard latency bound for blocking I/O, arbitrary child containment or a whole-process memory budget. Those remain hardening concerns.
