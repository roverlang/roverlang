# 0008 · Bundled SQLite and database authority

Accepted for the v0.7 alpha. See the [public contract](../specification.md#sqlite-persistence).

## Call boundaries

The three [registry handlers](../../src/stdlib/sqlite/mod.rs) open one connection per call. This keeps connection state and transaction lifetime identical for Lua, direct commands and structured calls. A transaction carries an ordered list of statements. Returning an open handle would tie a workflow to a particular process and require additional lifecycle and cancellation semantics.

Bind anonymous placeholders by index through prepared statements. Reject mismatched counts, named parameters and numbered slots. Each row becomes an object with unique column names. A duplicate label would overwrite data. Unsupported result values fail the whole call. Raw SQLite error messages can include SQL or user data, so translate them to stable diagnostic categories.

## Files and SQL authority

SQLite manages locking and rollback journals by filename through its own native filesystem implementation. The [connection policy](../../src/stdlib/sqlite/policy.rs) therefore requires an explicit database grant for the entire database and its associated journal. A read grant alone opens an existing database read-only. Mutations need both database grants since a write statement can also inspect existing data. The check precedes file inspection. Keep databases in trusted private directories. General file grants are separate and could independently expose the same bytes.

Resolve the trusted parent, reject final links and reparse points, and use SQLite's no-follow open flag. Restrict this alpha to rollback-journal databases. WAL uses additional sidecars and can require shared-memory writes even for queries. This implementation assumes trusted parent directories, filenames and database contents. It does not defend against hostile concurrent replacements or hard-link aliases.

Use an SQLite authorizer for parsed actions and disable virtual tables in user statements. Keep temporary data in memory and deny application-supplied transaction control, PRAGMAs and attached databases. Enable defensive mode and foreign keys. Disable trusted schema and double-quoted string literals. Bound result bytes and row count, configure SQLite limits, and install a progress callback across the whole call. A progress callback alone cannot bound lock waits, storage growth or the cost of one native operation.

The host begins an immediate transaction before installing the authorizer. It removes the hook only to commit after every mutation succeeds. Dropping the private connection rolls back on errors, including deferred constraint failures at commit. A failed operation may still have created an empty database file.

## Packaging and updates

The bundled feature compiles the SQLite 3.55.0 amalgamation with the binary. It removes a separate runtime installation and makes the project responsible for shipping engine updates. Recheck the version, imports, authorization behavior and notices when updating the lockfile.

| Component | Purpose | Notice |
| --- | --- | --- |
| rusqlite | Connections, prepared statements, limits and authorization hooks | [MIT](../notices/rusqlite-0.44.0.txt) |
| libsqlite3-sys | Bindings and bundled SQLite source | [Bindings license](../notices/libsqlite3-sys-0.41.0.txt) |
| fallible-iterator | Iterator support | [MIT](../notices/fallible-iterator-0.3.0.txt) |
| fallible-streaming-iterator | Streaming iterator support | [MIT](../notices/fallible-streaming-iterator-0.1.9.txt) |
| vcpkg | Build-time dependency | [MIT](../notices/vcpkg-0.2.15.txt) |

The [isolated Linux verifier](../../scripts/sqlite_isolated.py) builds a local image containing only the executable, its loader and native imports, and a Lua fixture. It runs without a network or mounted host data. Docker and Python are host-side test tools. See the [acceptance record](../verification-0.7.md) for measurements and platform coverage.
