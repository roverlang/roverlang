# 0012 · Agent evaluation and preflight

## Separate generation from execution

Keep paid model calls manual and outside CI. Use fresh Codex processes with the same documentation and tools for both models. Check for unexpected tool use, preserve first attempts, and change the feedback condition explicitly. Retain the full local record outside Git. Only reviewed successful Lua sources and aggregate evidence enter the repository. CI checks the SHA-256 of every accepted program before executing it on the platform's native release build.

## Diagnostic boundary

Let the embedded Lua compiler validate syntax first. For UTF-8 scripts, inspect tokens, the pristine VM globals and the actual operation descriptors without installing callbacks. Never try to resolve a dynamic call by running user code. The lexical analysis deliberately trades completeness for a small runtime and avoids adding a second Lua parser. Treat diagnostics as advice when globals are constructed dynamically. Script execution remains independent of the checker.

The grader sends only case categories, preflight hints, known runtime codes and numeric locations to a repair session. It excludes stack traces, arbitrary error text, execution output, fixture data and credentials. General CLI error messages can still contain user data. Keep transcripts private.

## Limits and failure semantics

Enforce the node budget in the JSON scan before deserialization. Count container nodes and scalar values, excluding object keys. Bound the key index separately. Apply this to complete input frames, including the MCP envelope. Preserve framework-specific responses to a rejected message. A following valid message must still execute.

Do not infer success from a zero exit alone. Inspect file contents, HTTP request order, transaction state and the active deployment pointer. Treat code generation, fixed-source replay and authored integration scenarios as distinct measurements.
