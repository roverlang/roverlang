# Working on Roverlang

Start with the [README](README.md) for executable behavior and the [roadmap](docs/roadmap.md) for the next milestone. The [specification](docs/specification.md) contains planned APIs. Mark examples clearly until they run.

## Local verification

Use stable Rust with Cargo, rustfmt, Clippy and a host C toolchain. Commit Cargo.lock. Run these commands from the repository root.

```sh
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo run --locked --release -- run examples/hello.lua
```

On Apple Silicon, if a Nix compiler wrapper cannot find `-liconv`, select the Apple SDK and linker for your current shell and retry.

```sh
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER=/usr/bin/cc
```

Run `cargo audit --deny warnings` with cargo-audit 0.23.0 and a freshly fetched advisory database. Run the additional release gates after building the release executable. Install rust-docs for compiler attribution, cargo-deny 0.22.3 for license and source checks and OpenSSL for disposable signature tests. Never enroll a production key as a test.

```sh
python3 scripts/regressions.py target/release/roverlang
python3 scripts/contract.py
python3 scripts/launch_smoke.py
python3 scripts/rehearse.py
python3 scripts/test_notices.py
python3 scripts/test_release_set.py
cargo deny --locked --exclude-dev check licenses sources
python3 scripts/guide.py
python3 scripts/resilience.py
python3 benchmarks/beta/replay.py
python3 benchmarks/beta/cohort.py
python3 benchmarks/advanced/verify.py
python3 benchmarks/comparison/replay.py
```

To exercise upgrades, pass the previous executable as an argument to `scripts/rehearse.py`. Only use `scripts/contract.py --update` for an intentionally reviewed baseline change.

## Commenting standard

Write Rustdoc for public behavior and internal boundaries where a caller can make a costly mistake. Explain why a limit exists, which invariants a handler relies on, and how OS-specific or partial failures are handled. Document surprising conversion rules with examples or a focused test. Prefer meaningful names to comments that repeat individual statements. Update comments and fixtures together when the contract changes.

## Milestone verification

Read both the milestone tasks and its exit criterion. Map each requirement to a test, a runnable example or recorded evidence. Repeat the check from a clean checkout and run the actual release binary on each target before checking a box. Keep implementation, verified platforms and future work distinct. After the release build, run `python3 scripts/standalone.py` for the offline acceptance check. Run `python3 scripts/hardening.py` against the release candidate for budget, audit and dry-run checks. Then run `python3 scripts/roverbench.py` to replay the [portable fixtures](docs/benchmarks.md) and capture the `ROVERBENCH` JSON line. The Python harness and its child fixture run only during verification.

## Review checklist

- Keep changes scoped to the current milestone. Record substantial design changes in `docs/decisions/`.
- Put each operation in one Rust handler with its schema, examples, error codes, permissions and side effects. Keep invocation adapters thin.
- Test success, invalid input, refusal and partial failure. For operations, compare outputs and effects across adapters. Use temporary directories, local fixtures and deterministic child processes.
- Preserve stdout for data. Avoid shell-dependent behavior and silent data loss. Document any target-specific behavior.
- Keep host access explicit. Review every Lua library and external dependency for effects, target support, license and impact on the final executable.
- Keep the BSD-3-Clause license, third-party notices and release checklist current. Never commit credentials or generated build artifacts.
- Update the README and roadmap when behavior changes. Report which platforms actually ran the tests. Compilation alone does not establish support.
