# 0011 · Stabilize the runtime contract

## Data and authority

Accept a named object at every struct boundary. Follow local schema references during validation, then let Serde decode the approved shape. Keep free-form JSON properties open. Reject duplicate keys before decoding into maps. Limit reported field paths to keys from the schema and array indexes. See [registry](../../src/registry.rs).

Keep pinned grants separate from transient state. A worker resets per-call cancellation, preview and deadline fields without replacing grants. Shared byte and value budgets live in [limits](../../src/lib.rs). Individual modules still enforce format-specific and side-effect limits. A preview is an explicit capability on a descriptor. The handler retains the last check before mutation.

## Script completion

In structured mode, reserve stdout for a single response. Capture the value at `rover.result` and wait for successful termination before delivering it. That protects result integrity even when a script mutates the original table or fails late. It cannot make external effects atomic. Check output errors and avoid retries on delivery failure. Keep the existing Lua text interface and limit MCP to individual operations.

## Compatibility and distribution

Use a versioned snapshot and verify the actual executable on each target. Exercise temporary signatures and tamper rejection before trusting a distribution process. Rehearsal keys are disposable. The public test key beside a package is insufficient evidence of publisher identity. A production trust root, platform-specific signing and release approval remain separate decisions.
