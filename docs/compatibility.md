# Frozen API v1

The [machine reference](api-v1.json) records names, argument order, schemas, examples, errors, permissions, preview availability and an MCP response. Generate it with `python3 scripts/contract.py --update` after a release build. Review the diff before accepting an intentional change. CI runs without the update flag and compares parsed JSON, including array order. The reference version is independent of the executable version.

From RC2, exit status 0 denotes success, 2 denotes usage failure and 1 denotes other reported failures. The 53 operation schemas, structured error codes and meanings, Lua argument order and MCP mappings are frozen for 1.0. Compare with the checked-in snapshot before release. For 1.x, preserve existing names, argument order, return shapes, permission requirements, error meanings and exit statuses. New optional inputs must preserve omission behavior. Clients should ignore additional response metadata and treat unknown errors as failures. Announce deprecations and replacement examples in the changelog before removing a feature in a major release. An urgent safety fix may tighten validation. Document such changes and migration steps.

## Migrating from 0.9.0

- Send nested options and transaction commands as named objects. Duplicate JSON keys are errors, including equivalent escaped spellings.
- Use `field` for a schema-owned argument path when present. It can include zero-based indexes. Refresh discovery for ranges. `DB_BUSY` indicates retry after backoff. An absent acknowledgement can mean a committed mutation. Reconcile state before retrying.
- JSON documents are limited to 64 containers on a path and 200,000 values. JSON writes check the encoded 8 MiB file limit before publication.
- Check `dry_run` on a descriptor or `roverlang/dryRun` in MCP metadata before invoking CLI preview. MCP does not accept a per-request preview switch.
- Existing text-mode scripts continue to work. Put literal parameters after `--`. Use structured mode only with scripts that explicitly produce a result.

## Migrating from 0.9.5

- Review `check` diagnostics for direct calls. Execution is independent of preflight. Unknown globals and inferred argument counts are best-effort checks. Clients can display optional `line` and `suggestion` fields.
- Budget the whole request under 200,000 JSON values, including the root and any transport wrapper. Split large read-only requests when possible. Keep related writes atomic.
- Tool names, operation schemas and grants remain covered by the v1 snapshot.

## Candidate targets

The [CI matrix](../.github/workflows/ci.yml) uses [GitHub-hosted runner labels](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). Every job checks the architecture reported by the running executable. A runner image establishes a tested configuration only after the job passes. It cannot establish the oldest compatible OS or system libraries.

| OS | x86-64 | ARM64 |
| --- | --- | --- |
| Linux | Ubuntu 24.04 | Ubuntu 24.04 ARM |
| macOS | macOS 15 Intel | macOS 15 |
| Windows | Windows Server 2025 | Windows 11 ARM |

The candidate qualification floor is Ubuntu 24.04.5 with glibc 2.39, macOS 15.8.3 with its system libraries, Windows Server 2025 build 26100 on x86-64 and Windows 11 build 26200 on ARM64 with the corresponding Windows system DLLs. Use current security patches. These are conservative qualification baselines based on [native runs](https://github.com/roverlang/roverlang/actions/runs/53184176342). Older systems, other Linux distributions, alternate C libraries and Windows on other editions remain unqualified. Recheck these floors if runner images change. Native import reports and upgrade checks run on the packaged executable.
