# 0002 · Common runtime

**Decision for v0.1.** Keep one operation catalog. All three adapters use it. MCP remains a future caller. Review the [specification](../specification.md) for user-visible behavior.

## Dispatch and data

- [Operation descriptors](../../src/stdlib/mod.rs) carry the public name, parameter order, grants, effects, errors, example and typed Rust function. Serde decodes the argument struct with unknown fields denied. Schemars derives both schemas. Position is separate because JSON property order cannot specify a calling convention.
- [The dispatcher](../../src/registry.rs) accepts portable values and associates each failure with the selected operation. [The Lua adapter](../../src/runtime.rs) rejects nonportable tables and supplies a marker for empty arrays. A private Lua wrapper raises the same error fields for `pcall`. Text scripts run in a fresh state with no raw module, debug or filesystem library.
- Code that can reach a resource enforces the declared policy through the invocation context. The permissions list on a descriptor is for discovery. A descriptive label alone cannot authorize an effect. The tests exercise each protected operation without a grant and check that writes leave no unauthorized destination.

## Directory handles and limits

Use `cap-std` and `cap-fs-ext` to walk directories relative to opened grants. Check membership before querying entries. Reject traversal and link following beneath roots. Inspect Windows reparse points as well as symlinks. Use `cap-tempfile` for staged replacement. Without overwrite, exclusive creation avoids a check-then-create race. Reads and copies share a bounded reader. Staging and bounded buffering trade memory and file identity for predictable failure behavior.

The alpha targets trusted scripts. Hard links, hostile writers changing directories during an operation, elevated processes and adversarial scripts require further review before any isolation claims. A subprocess grant trusts an executable and its arguments. It can start descendants outside the direct child's timeout. The loader, lexical path operations and diagnostics can expose path strings.

## Dependency and distribution review

| Addition | Purpose | License options from Cargo metadata |
| --- | --- | --- |
| serde, serde_json | Typed inputs and portable values | MIT or Apache-2.0 |
| schemars | Schema generation without a separate build step | MIT |
| cap-std, cap-fs-ext, cap-tempfile | Directory handles, link policy and staged writes | MIT, Apache-2.0 or Apache-2.0 with LLVM exception |
| tempfile | Test-only fixture directories | MIT or Apache-2.0 |

A [first Windows build](https://github.com/roverlang/roverlang/actions/runs/52879104515) passed tests but imported `VCRUNTIME140.dll` from the runner. [Cargo target settings](../../.cargo/config.toml) now select the static CRT for MSVC. The [standalone test](../../scripts/standalone.py) inspects binary imports and checks the actual executable in a fresh directory. System libraries remain platform-specific. Collect full dependency notices before distributing binaries.

## Review when extending the catalog

Revisit the in-memory file cap and capture limits when streaming is introduced. Add cancellation and process-tree cleanup before making a persistent agent server. Maintain compatibility fixtures for direct commands, Lua and JSON. Record any new grants and introduce negative tests before enabling effects.
