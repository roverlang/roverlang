# Contributing to Roverlang

Roverlang is a pre-release Rust application with an embedded Lua runtime. We welcome small fixes, clearer examples and reports of different behavior on Linux, macOS and Windows. Start with the [quick start](README.md) and [roadmap](docs/roadmap.md).

## Report an issue

Check for an existing report. For ordinary bugs, include the Roverlang version, OS, CPU architecture, a minimal reproducer using synthetic data, the grants you supplied, the expected result and the observed exit code. Remove secrets and personal paths. Use [private security reporting](SECURITY.md) for suspected vulnerabilities.

Before starting a new operation, discuss the workflow it enables, how the existing operations fall short, the minimum permissions required and how it should behave on each platform.

## Make a change

1. Fork the repository, clone your fork and create a topic branch from the latest main. Check your Git author email before committing. Use a GitHub no-reply address if you prefer.
2. Install Rust 1.100.1 with rustfmt and Clippy, a native compiler and CMake. Commit Cargo.lock when dependencies change. Keep the executable self-contained.
3. Add a regression test for the observed behavior. Keep examples deterministic and use temporary directories, local fixtures and synthetic inputs. Avoid real services, personal data and production credentials.
4. Run the core checks from the repository root.

```sh
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo run --locked --release -- run examples/hello.lua
python3 scripts/contract.py
```

Use Python 3.11 or newer for verification. The [full checklist](AGENTS.md) covers offline use, package checks and workflow replay. Run relevant checks and state which platforms you tested. Model generation uses account resources and is never required for a contribution. Do not enroll a signing key.

## Review criteria

- Keep one handler and one descriptor per operation. Check grants before effects. Cover success, refusal, invalid input and partial failure. Compare Lua, direct calls, JSON and MCP when applicable.
- Explain invariants, failure handling and platform-specific decisions in comments. Use Rustdoc for public behavior. Update documentation and examples with the implementation.
- Respect the [v1 compatibility policy](docs/compatibility.md). Never refresh the API snapshot just to make a check pass. Explain the compatibility and migration impact of an intentional change.
- Explain dependency choices, target support, license and executable size impact. Include required notices. Exclude generated binaries, model transcripts, private logs and credentials.
- Open a focused pull request with verification evidence. Use the existing BSD-3-Clause license for contributions. Be respectful, assume good intent and keep discussion focused on the work.
