# 0010 · Bound script work and preview selected mutations

Accepted for the v0.9 release candidate.

## Decision

Use the [Lua adapter](../../src/runtime.rs) for interpreter-specific budgets. Use the [host context](../../src/permissions.rs) to carry deadlines, cancellation and invocation modes. Keep the existing per-operation limits for native code and stdio sessions. This requires no new runtime dependency.

Lua counts allocations inside its VM. A compact Lua graph can expand enormously when converted to a JSON tree, so the adapter separately charges every expanded value and every copied string before allocating Rust data. The instruction hook shares a counter across coroutines. A caught hook error leaves a visible failure state. The adapter checks this state before dispatching more host work and before declaring the script successful.

The script deadline shortens local process and HTTP deadlines. Monotonic time avoids wall-clock adjustments. Additional cancellation checks cover tree traversal, recursive removal, hashes, moves and staged replacement. OS calls can block between checks. Only the supervisor can enforce a hard deadline across an entire process.

## Preview

Support a narrow allowlist in the [registry](../../src/registry.rs). Preview and execution use the same typed arguments and grant checks. Return before opening a destination for writing, creating a temporary file or performing a rename. The JSON adapter replaces the normal operation value with a labeled preview. Other adapters reject the flag so a script cannot interpret a preview as a completed mutation and proceed with dependent actions.

Adding an operation requires identifying the first side effect, guarding it and testing successful, refused and failed previews against a snapshot. Running the operation and trying to undo it would expose transient changes and fail for irreversible effects.

## Diagnostics

Use a fixed event schema with static operation names, effects and outcome codes. No filtering rule can reliably distinguish secrets from ordinary paths, exception text or child output. Keep caller data outside the event entirely. Reject live child output when stderr is used for audit. Preserve structured results on stdout and encourage clients to protect them. Logging is best effort because failing an already committed operation on a logging error could induce a duplicate retry.

See the [contract](../specification.md#script-budgets) and [operational review](../hardening.md).
