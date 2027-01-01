# Roadmap to 1.0

**Current stage:** 1.0.0-rc.4 pre-release evaluation. No release has been published. Work proceeds in order of verified behavior. The [specification](specification.md) describes the candidate contract. Check off work only when its tests and documentation are in the repository.

## Milestone 0 · Foundation

- [x] Create the independent private repository and select BSD-3-Clause.
- [x] Record the vision, design decisions, architecture, contributor guidance and release plan.
- [x] Compile Lua 5.5 into the Rust executable and run [hello.lua](../examples/hello.lua).
- [x] Add syntax-only checking, CLI error handling and integration tests.
- [x] Configure [CI](../.github/workflows/ci.yml) for Linux, macOS and Windows. Each job runs tests and the release executable.

## First operation

**Verified.** The first operation exercises each step below. See the [acceptance record](verification-0.1.md) for the corresponding tests.

1. Define the operation descriptor, typed arguments, text result, stable error, invocation context and required read access.
2. Implement a bounded UTF-8 read with explicit read roots and no implicit access to the working directory.
3. Expose one handler through Lua, the CLI and JSON. Generate `api fs.read --json` and its example from the descriptor.
4. Feed each adapter the same temporary fixture. Compare results for spaces and Unicode in paths, empty text, CRLF, missing files, bad UTF-8, denied paths and link escapes.
5. Verify the denied case reveals no content or existence information. Verify structured errors and process exit status. Update the README with a runnable example.

## 0.1 · Common runtime

- [x] Deliver the first operation and its adapter parity tests.
- [x] Add `eval`, `guide`, `api`, `call`, explicit grants and machine-readable diagnostics.
- [x] Implement all 20 [catalog operations](specification.md#operation-catalog) in six modules. Review every schema and permission.
- [x] Provide runnable filesystem and build examples. Add a task that creates a JSON report in a temporary directory.
- [x] Exercise the same scripts in all three OS jobs. Record CPU, binary size, startup and runtime dependencies.
- [x] Confirm an agent can discover and execute a task offline using just the binary and the task description.

**Exit criterion:** the documented examples pass from a clean checkout and a standalone executable. Each operation has one handler, three adapters and tests for success, failure and access control where applicable.

**Status:** passed on Linux x86-64, macOS ARM64 and Windows x86-64. [Verification details](verification-0.1.md) include binary measurements, dependency lists, the offline task and outstanding platform coverage.

## 0.2 · Filesystem operations

- [x] Deterministic traversal and file globs cover nested directories, hidden files, Unicode ordering and cycles.
- [x] Temporary files and directories use exclusive creation under explicit grants.
- [x] Moves reject missing sources and existing destinations. Removal requires independent delete permission and explicit recursion.
- [x] All six additions run through Lua, CLI and JSON. Test denied targets, link escapes, traversal limits and no unintended changes on preflight failure.
- [x] Run the examples from a fresh checkout and a standalone executable on all three CI operating systems.

**Status:** [Acceptance record](verification-0.2.md) and [implementation decisions](decisions/0003-filesystem.md).

## 0.3 · Process automation

- [x] Check literal argument boundaries, exit 7, explicit environment and closed stdin.
- [x] Drain both streams concurrently and verify exact output at the cap and explicit failure above it.
- [x] Deliver live UTF-8 events before exit and preserve the final response.
- [x] Verify timeout cleanup of a grandchild holding both pipes and an exclusive file lock.
- [x] Run the standalone process example on Linux, macOS and Windows.

**Status:** [Acceptance record](verification-0.3.md) and [implementation decisions](decisions/0004-process.md).

## 0.4 · HTTP, TLS, REST and downloads

- [x] Verify REST requests, responses and binary downloads across Lua, CLI and agent JSON.
- [x] Check origin grants before connecting and write grants before downloading. Bound same-origin redirects and refuse cross-origin forwarding.
- [x] Reject an untrusted TLS certificate and verify a local positive control.
- [x] Test timeouts, response limits, interrupted transfers and preservation of existing files.
- [x] Run a standalone executable against a local service on Linux, macOS and Windows.

**Status:** [Acceptance record](verification-0.4.md) and [implementation decisions](decisions/0005-http.md).

## 0.5 · Data processing

- [x] Round-trip CSV, YAML and TOML with Unicode, quotes and nested data where supported.
- [x] Reject malformed documents and values that cannot be represented without losing information.
- [x] Verify Unicode regular expressions, literal replacement, text encodings and signed Unix milliseconds.
- [x] Compare all 14 additions across Lua, direct commands and agent JSON.
- [x] Check the standalone report on Linux, macOS and Windows.

**Status:** [Acceptance record](verification-0.5.md) and [implementation decisions](decisions/0006-data.md).

## 0.6 · Archives and file integrity

- [x] Round-trip ZIP, TAR and GZIP with binary files, nested directories and Unicode names.
- [x] Verify SHA-256 against a known digest and refuse mismatches before extraction.
- [x] Reject traversal, conflicting names, links, special entries and corrupt inputs.
- [x] Enforce input, expanded byte, entry and depth limits without publishing partial trees.
- [x] Exercise all eight operations through Lua, CLI and agent JSON. Verify interoperability with independent archive readers on Linux, macOS and Windows.

**Status:** [Acceptance record](verification-0.6.md) and [implementation decisions](decisions/0007-archives.md).

## 0.7 · SQLite and persistence

- [x] Compile SQLite into the executable and verify operation in a minimal Linux container without a separate SQLite installation.
- [x] Reopen committed databases across processes and bind scalar parameters through Lua, CLI and agent JSON.
- [x] Roll back schema and data changes on statement errors and deferred constraint failures.
- [x] Check file-specific grants, read-only queries, SQL authorization, lock handling and result limits.
- [x] Run standalone database examples and inspect native imports on Linux, macOS and Windows.

**Status:** [Acceptance record](verification-0.7.md) and [implementation decisions](decisions/0008-sqlite.md).

## 0.8 · MCP over stdio

- [x] Discover all 53 tools with registry schemas and validate requests.
- [x] Call tools, handle structured failures and continue the session.
- [x] Verify that the client cannot broaden process grants.
- [x] Cancel a running process tree and a queued write.
- [x] Run the initial five RoverBench fixtures on all three platforms and retain raw results.

See the [acceptance record](verification-0.8.md) and [design decision](decisions/0009-mcp.md).

## 0.9 · Hardening and verification

- [x] Apply VM and conversion budgets and propagate script deadlines.
- [x] Check grant boundaries, queue saturation, cancellation and child process assumptions.
- [x] Verify metadata-only audit records with synthetic secrets.
- [x] Test supported previews and reject unimplemented dry runs.
- [x] Record residual risks and run release candidates on Linux x86-64, macOS arm64 and Windows x86-64.

See the [acceptance record](verification-0.9.md) and [operating guidance](hardening.md).

## Readiness iterations

- [x] 0.9.1 · Pass eight corrective regression checks.
- [x] 0.9.2 · Separate grants and invocation state, unify budgets and improve diagnostics.
- [x] 0.9.3 · Support script arguments, structured inputs and results.
- [x] 0.9.4 · Snapshot the candidate API and exercise all six target combinations.
- [x] 0.9.5 · Rehearse package verification, test signing, upgrade and rollback, and realistic workflow replay.
- [x] Measure independent Roverlang agent generation and repair rates. See [protocol and results](verification-0.10-0.13.md#model-results).

See [verification and remaining limits](verification-0.9.x.md). Keep production publication separate from testing.

## Agent readiness

See [verification, results and remaining gaps](verification-0.10-0.13.md). Luna first-attempt performance remains below target.

- [x] 0.10.0 · Record five baseline tasks, five trials each for Luna and Sol, and verify unchanged accepted sources on all six targets.
- [x] 0.11.0 · Exercise every module example and diagnose direct Lua call errors before execution. Verify structured feedback.
- [x] 0.12.0 · Run five advanced workflows with independent success, refusal and recovery checks on each target.
- [x] 0.13.0 · Enforce hardening regressions, repeat stress and resource measurements, and rehearse upgrade and rollback.

## 0.2–0.9 · Build out the standard library

| Release | Scope | Evidence required to finish |
| --- | --- | --- |
| 0.2 | File trees, globbing, temporary files, moves and deletion | Fixture trees with Unicode, hidden files, nested directories, links and denied targets. A missing source never reports success |
| 0.3 | Process streaming, timeouts, argument handling and environment | Child fixtures echo literal arguments, exit 7, fill both pipes and time out. Verify cleanup and complete output or explicit limits |
| 0.4 | HTTP, TLS, REST and downloads | Local test server covers redirects, failed TLS, network policy, size limits and interrupted downloads |
| 0.5 | CSV, YAML, TOML, regex, encoding and time | Round-trip fixtures for supported values. Explicit errors for malformed or unrepresentable input |
| 0.6 | ZIP, TAR, GZIP and file hashes | Round trips, checksum failure, traversal rejection and bounded extraction tested on each OS |
| 0.7 | Bundled SQLite and persistence | Transactions, rollback, bound parameters and access controls verified on a machine without SQLite installed |
| 0.8 | MCP over stdio, discovery, validation and agent diagnostics | A client discovers schemas, performs a call, handles failure and cancels. Transport grants cannot exceed process policy. Run RoverBench |
| 0.9 | Hardening, audit, resource budgets and platform coverage | Test policy boundaries, cancellation, secret redaction, process isolation assumptions and supported dry runs. Record residual risks and run release candidates on target hardware |

Permissions and diagnostics evolve with each module. Hardening reviews the whole system. Keep the library focused on common operations. Roughly 100–150 operations is a planning estimate, not a release requirement.

## 1.0.0-rc.1 · Private qualification

See [RC1 notes](rc1.md) and [security review](security-review.md). Require the locked-dependency audit, six native jobs, packaged interface checks, tamper rejection and offline rollback before evaluating promotion. See the [independent review handoff](independent-review.md), [notice inventory](third-party-review.md) and [publisher custody procedure](signing.md). Independent approval and production enrollment remain open.

## 1.0.0-rc.2 · Distribution rehearsal

See [RC2 gates](rc2.md). Keep production credentials offline and unprovisioned.

## 1.0.0-rc.3 · Agent evaluation

See [RC3](rc3.md). Require actual agent generations, replay, recovery and performance evidence.

## 1.0.0-rc.4 · Agent reliability

See [RC4](rc4.md) for the frozen v1 checks, compact discovery, advisory diagnostics, cookbook, 200 generation trials, native replay and performance gates. Record first attempts separately from repairs and count every false success.

## 1.0 · Stable release checklist

- [x] Freeze versioned schemas, stable errors and operation semantics. Document deprecation, migration and compatibility policies.
- [ ] Publish a support table with minimum OS and runtime library versions. Test Windows, macOS and Linux on x86-64 and ARM64. Document any reduction in scope before announcing support.
- [ ] Verify freshly packaged binaries offline without Lua, Cargo or an external package manager. Exercise each documented interface and example.
- [ ] Complete the security review. Document trust assumptions, permission defaults, limitations and a private vulnerability reporting channel.
- [ ] Review [benchmark results](benchmarks.md) and explain missed targets. Resolve all false-success cases.
- [ ] Produce versioned artifacts, checksums, signatures, BSD-3-Clause text and required third-party notices. Rehearse installation, upgrade and rollback.
- [ ] Prepare the changelog, API reference, agent guide, quick start and release notes. Confirm distribution audience separately. A release does not change repository visibility.

## Planning estimate

For one focused developer, allow the first week for foundation and the registry, week two for the initial library, weeks 3–4 for files, processes and networking, and weeks 5–8 for more batteries. Budget weeks 9–12 for agent integration and compatibility. Months 4–6 are a provisional window for hardening and release preparation. Re-estimate after the first operation and the first cross-platform benchmark.
