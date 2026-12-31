# SQLite acceptance record

Development build `0.7.0-alpha.1` adds `sqlite.query`, `sqlite.execute` and `sqlite.transaction`. See the [contract](specification.md#sqlite-persistence) and [implementation decision](decisions/0008-sqlite.md).

## Evidence

The [SQLite integration tests](../tests/sqlite.rs) launch separate processes for each call and check persisted results in disposable directories.

| Requirement | Check |
| --- | --- |
| Transactions and persistence | Create a schema and insert a row atomically. Commit another insert and read both values from a separate process through Lua, CLI and agent JSON |
| Rollback | Verify that SQL errors, missing bindings, duplicate values and caller-supplied transaction control roll back prior data and schema changes. A deferred foreign-key failure at commit also leaves both tables empty |
| Contention | Hold a writer lock, observe `DB_BUSY` in a second process, release the lock and confirm a single successful insert |
| Bound parameters | Preserve punctuation resembling SQL, quotes, Unicode, NUL, signed integers, real values, booleans and null. Reject object parameters, numbered or named placeholders and mismatched counts |
| Access controls | Withhold each required grant separately. Check exact file scope and independence from raw file grants. Reject secondary databases, linked files, linked journals, WAL sidecars, arbitrary PRAGMAs, extension loading and transaction control |
| Portable results | Reject duplicate keys, BLOBs, invalid UTF-8, nonfinite results, excess rows and an unbounded recursive query |
| Standalone deployment | [Verifier](../scripts/standalone.py) checks imports, runs [sqlite.lua](../examples/sqlite.lua) with an empty PATH and reads committed data with a separate read-only process |
| No installed SQLite | [Linux isolation check](../scripts/sqlite_isolated.py) executes the example as an unprivileged user in a network-disabled container with a read-only root and disposable writable database directory. No SQLite CLI, shared SQLite library, shell, Python runtime or package manager is present |

## Clean checkout

An independent Apple Silicon clone passed formatting, Clippy with warnings denied, all 42 tests, the release hello script, standalone verification and all ten README shell blocks. All 53 operation names matched the public catalog. Each new descriptor example ran through the JSON adapter against the clean release build.

## Platform results

[CI run 52966385211](https://github.com/roverlang/roverlang/actions/runs/52966385211) verified implementation commit `97963bb`. Every target passed 41 integration tests, the TLS unit test and the release examples. Each executable reported SQLite 3.55.0. No native SQLite import appeared. The separate Linux container ran with the loader, libc, libm and libgcc_s. The CI job timeout increased from 15 to 25 minutes for cold builds of bundled native dependencies. The Windows job took 14 minutes and 6 seconds.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| Linux x86-64 | 11,436,792 | 2.278 ms |
| macOS ARM64 | 9,277,296 | 4.314 ms |
| Windows x86-64 | 9,940,480 | 11.075 ms |

The new operations added about 1.9–2.3 MB per executable relative to [v0.6](verification-0.6.md). Each remains below the [15 MiB planning target](benchmarks.md). Startup medians reflect 25 warm empty-script launches per runner. They are smoke measurements only. The minimal container test ran on Linux only. Additional platforms and adversarial concurrent file changes remain unverified. No release was published.
