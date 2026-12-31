# 0001 · Runtime foundation

**Accepted for Milestone 0.** Scope covers the first stable release. Revisit individual choices in a new decision record with evidence and migration costs.

| Decision | Why | Consequence |
| --- | --- | --- |
| Start an independent repository | The predecessor showed that a small native script host is viable. We have no requirement for PascalScript compatibility. | Preserve HEATHER separately. Carry forward regression cases, including false copy success, truncated process output and incorrect exit codes. |
| Use Rust 2024 and Cargo | Typed operation definitions and safe host code help with paths, process pipes and structured errors. | Track native dependencies, build time and executable size. The embedded C runtime still requires review. |
| Embed Lua 5.5 through vendored mlua | Compact scripts, table values and ordinary Lua syntax suit automation. | Require a C compiler at build time. Lua syntax checks cannot catch every misspelled API or type mismatch. |
| Keep the core independent of Lua | A single operation should work from an agent call and a script with identical policy. | Translate values at the boundary. Keep Lua state and JSON transport out of operation handlers. |
| Ship one executable per target | Native artifacts fit ordinary installation, signing and OS compatibility tests. | Build and test a matrix. Universal multi-OS binaries remain an experiment. |
| Begin with synchronous calls in one crate | This keeps the first file operation easy to trace. | Introduce parallel scheduling, async I/O or workspace crates when workload evidence warrants them. |
| Use BSD-3-Clause | Project license selected by the owner. | Keep the [license](../../LICENSE) in source and release distributions. Collect notices for bundled dependencies separately. |

Alternatives considered include a C host for minimum footprint, Cosmopolitan for a universal artifact, and Luau for optional typing. Reopen those decisions if size, distribution or agent correction rates miss the [benchmark goals](../benchmarks.md).
