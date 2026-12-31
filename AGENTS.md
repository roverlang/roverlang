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

## Review checklist

- Keep changes scoped to the current milestone. Record substantial design changes in `docs/decisions/`.
- Put each operation in one Rust handler with its schema, examples, error codes, permissions and side effects. Keep invocation adapters thin.
- Test success, invalid input, refusal and partial failure. For operations, compare outputs and effects across adapters. Use temporary directories, local fixtures and deterministic child processes.
- Preserve stdout for data. Avoid shell-dependent behavior and silent data loss. Document any target-specific behavior.
- Keep host access explicit. Review every Lua library and external dependency for effects, target support, license and impact on the final executable.
- Keep the BSD-3-Clause license, third-party notices and release checklist current. Never commit credentials or generated build artifacts.
- Update the README and roadmap when behavior changes. Report which platforms actually ran the tests. Compilation alone does not establish support.
