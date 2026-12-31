# Process automation acceptance record

Development build `0.3.0-alpha.1` extends the existing `process.run` operation. See the [contract](specification.md#process-execution), [design decision](decisions/0004-process.md) and [fixture source](../tests/fixtures/process_child.rs).

## Evidence

| Requirement | Check |
| --- | --- |
| Literal arguments and status | [Process integration test](../tests/process.rs) compiles a child in a path containing a space. It checks empty arguments, Unicode, spaces, quotes, trailing backslashes and shell syntax byte for byte. Exit 7 is returned as data |
| Environment | The child checks that a parent variable is absent, explicit empty and embedded-equals values survive, and stdin reaches EOF. Invalid names, NUL and out-of-range timeouts produce `INVALID_ARGUMENT` |
| Simultaneous capture | Two concurrent writers fill stdout and stderr with different bytes. Both strings match all 1,048,576 bytes. One extra stderr byte fails with `LIMIT_EXCEEDED`. Invalid UTF-8 fails explicitly |
| Streaming | The child waits for a file acknowledgement after flushing a marker and part of a euro sign. It completes the character only after the parent reads the event. Reconstructed streams match the final result |
| Timeout and cleanup | A grandchild locks a file, prints confirmation, holds both pipes and sleeps ten seconds. With a two-second timeout the invocation returns in under seven seconds, reports the timeout, preserves confirmation and permits immediate exclusive locking |
| Adapter parity and grants | [Catalog suite](../tests/catalog.rs) exercises the registry through Lua, CLI and agent JSON, checks denial, stdout overflow, a nonzero script exit and a busy-loop timeout |
| Standalone execution | [Offline verifier](../scripts/standalone.py) runs [process.lua](../examples/process.lua) against a copied release executable with an empty PATH and compares the reported version with a direct invocation |

## Reproduction

Run the [local checks](../AGENTS.md) from a fresh clone. The test fixture uses the Rust compiler during testing only. An independent Apple Silicon checkout passed formatting, Clippy with warnings denied, all 20 integration tests, the release hello script, standalone verification and all six [README](../README.md) shell blocks.

## CI measurements

[Run 52948564800](https://github.com/roverlang/roverlang/actions/runs/52948564800) passed all checks on implementation commit `d14f903`. Each runner executed the release binary. Startup is the median of 25 warm empty-script launches, a smoke measurement that varies with machine load.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| Linux x86-64 | 1,737,344 | 1.433 ms |
| macOS ARM64 | 1,512,496 | 3.479 ms |
| Windows x86-64 | 1,938,944 | 9.314 ms |

No executable imported external Lua or a Visual C++ redistributable DLL. Linux still uses the platform loader, libc, libm and libgcc_s. macOS imports libSystem and libiconv. Windows uses system DLLs. Other architectures remain unverified. These tests cover ordinary descendants within the process group or job. Unix descendants that deliberately detach are outside the cleanup guarantee. No release was published.
