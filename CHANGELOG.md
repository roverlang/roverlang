# Changelog

## 1.0.0-rc.4 · Agent reliability

- Add compact signatures and advisory JSON diagnostics for module bindings and Lua pattern classes. Preserve all 53 v1 operation schemas.
- Expand the [agent evaluation](benchmarks/beta/README.md) to ten workflows and verify every accepted submission by digest. See [RC4](docs/rc4.md) and the [cookbook](docs/cookbook.md).

## 1.0.0-rc.3 · Private evaluation

- Evaluate automation across four scripting environments. Keep the frozen registry and grant model unchanged. See [RC3](docs/rc3.md).

## 1.0.0-rc.2 · Distribution rehearsal

- Freeze API v1, declare private platform floors, add target-specific SBOMs and verify compiler attribution. Rehearse native upgrades and six-package signing with disposable keys. See [RC2](docs/rc2.md).

## 1.0.0-rc.1 · Private candidate

- Restrict registry calls with repeatable `--allow-op=NAME` and scope HTTP origins to GET and HEAD with `--allow-net-read=ORIGIN`.
- Limit API and MCP discovery to selected operations. Audit mode now withholds free-form structured failure details. Use error codes for automated decisions.
- Exercise installed examples and MCP discovery in the package rehearsal. Verify the signed manifest and archive bytes before extraction. Include a verification helper, policy, inventory and notices.
- Keep the 53 operation schemas unchanged. See [migration and release notes](docs/rc1.md).

## 0.13.0

Bound JSON inputs before allocation, exercise contention and cancellation, and record resource targets and agent replay.

## 0.10.0 through 0.12.0

Added Luna and Sol benchmarks, Lua preflight, executable module guidance and advanced workflow fixtures.

## Through 0.9.5

Established the embedded Lua runtime, registry, CLI, JSON and MCP interfaces, permission grants, portable standard library and offline release rehearsals.
