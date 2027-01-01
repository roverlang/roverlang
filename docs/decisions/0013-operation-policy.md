# 0013 · Narrow agent sessions at the registry boundary

Keep the existing host resource grants. Add optional selection by exact operation name so a process can expose a smaller API without creating new ambient permissions. Derive valid names from the immutable registry. Reject an unknown name during initialization. Check the selection in Operation::invoke for all adapters and library callers. Keep the selection with grants so worker cancellation and state reset cannot change it.

MCP lists only selected tools and treats other names as absent. The Lua adapter keeps its bindings so pcall can capture a normal permission error. The checker remains independent of runtime policy. Standard Lua facilities and structured input helpers remain available.

HTTP method restrictions apply at the shared transport boundary. An unrestricted grant and a GET/HEAD grant for one origin combine additively. A method restriction cannot establish that the service is free of side effects.

Redact failures only at audited output boundaries. A Lua handler can still inspect an error internally. Successful output remains data and must be protected by the caller. Build redacted failures from known code and operation metadata instead of trying to scrub strings after serialization.
