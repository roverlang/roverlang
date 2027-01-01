# 1.0.0-rc.3 · Agent evaluation

Keep the [RC2 release gates](rc2.md) and frozen operation contract. Rehearse upgrades from RC2. The [comparison](https://github.com/roverlang/roverlang/tree/main/benchmarks/comparison) measures complete workflow generation alongside Python, Bash and PowerShell. Use [advanced fixtures](../benchmarks/advanced/README.md) for multi-module write, service, backup and rollback scenarios. These are separate from fresh generations.

## Notes for agents

- Keep the caller's origin including its variable port. For example, append `"/status"` to `rover.input().origin`. A read grant for that origin is sufficient for a GET.
- Use `json.array()` for an empty list. A plain empty Lua table is an object. Materialize arrays before appending, and compare explicit nulls with `json.null`.
- In a file loop use `for _, relative_path in ipairs(files) do`. A variable named `path` hides the built-in module. Use `path.join({"input/dist", relative_path})` to construct the filename. A nil `join` call now suggests checking for this collision.
- `hash.sha256(path)` hashes file bytes. For a manifest, validate the filename before joining it to the input directory. Avoid loading arbitrary binary data as text.
- On successful structured output call `rover.result(value)` once. It stages the result. Add `return` to stop at an early success. On failure raise an error and let the host return a nonzero status.
- Pass paths relative to the process working directory. Keep read, write and network grants separate. Use `check FILE --json` for preflight suggestions and preserve the original permissions during repairs.

This candidate cannot authorize stable distribution. The production signer remains inactive.
