# Architecture

The [CLI](../src/main.rs) binds a [registry](../src/registry.rs) of [53 operations](../src/stdlib/mod.rs) to direct commands and single JSON requests. The [Lua adapter](../src/runtime.rs) installs the same definitions in a fresh VM. The [host context](../src/permissions.rs) supplies grants to handlers. The [MCP adapter](../src/mcp.rs) reuses the registry and one host context per session. [Script budgets](specification.md#script-budgets) combine VM accounting with host checks. The [hardening decision](decisions/0010-hardening.md) covers cancellation, audit and preview boundaries.

## One operation, several callers

```mermaid
flowchart TD
    Lua[Lua functions] --> Registry
    CLI[CLI commands] --> Registry
    JSON[JSON calls] --> Registry
    MCP[MCP over stdio] --> Registry
    Registry[Operation registry] --> Validate[Decode and validate typed arguments]
    Validate --> Policy[Check capabilities and limits]
    Policy --> Handler[Native Rust handler]
    Handler --> Result[Typed result or stable error]
    Result --> Adapter[Return through the calling adapter]
    Registry --> Docs[Help, agent guide, schemas and examples]
```

An adapter owns its wire format. It cannot grant permissions or implement operations independently. A Rust API error has a stable code, operation name and structured context. Translate it once per adapter. Keep raw platform errors available for diagnosis without making callers parse them.

## Rust module boundaries

| Area | Owns | Dependency rule |
| --- | --- | --- |
| `main.rs` | Parse flags, choose a command, map exit codes | Keep host operations out of argument parsing |
| `lib.rs`, `permissions.rs` | Context, portable values, results, errors and cancellation | No Lua or transport types |
| `registry.rs` | Operation definitions, schema generation, dispatch and examples | Reject duplicate names and missing policy metadata |
| `permissions.rs` | Pinned grants, path boundaries and per-call state | Default deny host access. No interactive grants during agent calls |
| `stdlib/` | Native implementations by module | Access external resources through the authorized context |
| `runtime.rs` | Lua state, type conversion, bindings and hooks | Restrict libraries and load text source only |
| `main.rs`, `mcp.rs` | JSON calls and MCP over stdio | Keep logs off protocol stdout |

The binary and library share one crate. The table describes responsibilities. Narrow modules currently live in individual Rust files. Keep the public function signatures independent of the choice of interpreter.

## First implementation example

The registry defines `fs.read` with a typed `PathArg { path }`, string output, required `filesystem.read` capability and the errors in the [specification](specification.md). Use one descriptor for its CLI argument name, Lua position, schema, examples and documentation. Derive serializable types and schemas where possible. Serde decodes typed inputs and Schemars generates their schemas.

1. Parse the adapter input into the same arguments. Reject unknown fields and avoid lossy coercion.
2. Resolve relative paths against the invocation directory. Authorize the requested resource before opening it. Keep the caller's spelling for diagnostics.
3. Read through a bounded reader. Decode strict UTF-8. Preserve whitespace and line endings.
4. Return the text or a typed error. Render as a Lua string, CLI text or JSON value.
5. Test the same fixture through every adapter. Verify refusal outside an allowed root and absence of unauthorized effects.

## Trust boundaries

- **Milestone 0** accepts trusted text source. The initial loader reads the file named by the user. Lua has selected computation libraries, with raw OS, file, module and debug interfaces omitted. This is not a sandbox.
- **Host operations** require an explicit policy supplied by the caller outside the script. Restrict granted roots, reject traversal and link escapes, and address races between validation and access. Use handle-relative operations where available. Fail closed if a boundary cannot be enforced.
- **Subprocesses** can exercise the user's OS permissions. Keep execution disabled by default, pass argument vectors directly, limit inherited environment and restrict executable resolution. An allowed program can do more than the Lua host permits. See [process supervision](decisions/0004-process.md) for pipe limits and process lifetimes. Use OS isolation for hostile code.
- **Budgets** must account for Lua execution, native allocations, output, blocking I/O, network requests and process trees. A Lua hook alone cannot interrupt every host call.
- **Network and archives** require explicit policies for redirects, destination addresses, extraction paths and expanded sizes. Record effects without storing secrets or file contents in audit logs.
- **Persistent clients** get separate request state, clear cancellation behavior and no shared mutable Lua globals by default. A protocol message cannot expand its own grants.

## Filesystem boundaries

Traversal, globbing and recursive removal share a [bounded directory walk](../src/stdlib/tree.rs). [Temporary creation and move](../src/stdlib/changes.rs) use checked directory handles. See the [filesystem decision](decisions/0003-filesystem.md) for link behavior and platform tradeoffs.

## Data boundaries

The [format handlers](../src/stdlib/formats/mod.rs) work on portable values and strings. They compose with the existing file and HTTP operations. The [data decision](decisions/0006-data.md) describes loss checks, explicit conversion rules and the wall clock.

## Archives

The [archive codecs](../src/stdlib/archive/codecs.rs) parse bounded buffers. A [shared tree plan](../src/stdlib/archive/plan.rs) checks names, conflicts and expanded sizes before writing. A no-replace rename publishes the staged directory. The [archive decision](decisions/0007-archives.md) covers verification, supported formats and residual risks.

## SQLite

[SQLite operations](../src/stdlib/sqlite/mod.rs) open one connection per call. The [connection policy](../src/stdlib/sqlite/policy.rs) enforces exact database grants and limits SQL actions. The [SQLite decision](decisions/0008-sqlite.md) explains transaction ownership, rollback journals and deployment verification.

## Component review

See the [runtime decision](decisions/0002-common-runtime.md) for the current dependencies. The [HTTP decision](decisions/0005-http.md) covers synchronous requests, origin grants and TLS. Measure size, licensing, portability and update burden before adding any dependency. See the [foundation decision](decisions/0001-foundation.md).
