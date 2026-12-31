# Private package rehearsal

After the locked release build, run `python3 scripts/rehearse.py`. Python, Cargo and OpenSSL are build or verification tools. No application package manager is required. The script creates a target-specific ZIP in `target/rehearsal` with the executable, project license, Cargo.lock, examples, documentation, a dependency inventory, crate license files and Lua's notice from its bundled header. Inventory includes build dependencies and may include tools that contribute no runtime code. Review nested vendored notices before distribution.

The script writes a SHA-256 manifest, signs it with a fresh temporary test key, checks the signature, tests rejection of a changed manifest and verifies the archived bytes before extraction. It unpacks into disposable storage, compares the binary and API, then runs workflows with an empty PATH. Private keys are discarded when the temporary directory closes. Rehearsal files are local test artifacts. Do not distribute them.

For the upgrade check, pass the path of a different previously built executable for the same host. The verifier installs that binary in a temporary directory, retains a rollback copy, replaces the active executable with the unpacked candidate and restores the previous executable. It checks version identity after each transition. This covers a single executable in an isolated installation. Package managers, in-use binary replacement and production key custody require separate testing.

## Workflow cases

The [verifier](../scripts/workflows.py) creates synthetic fixtures in a fresh directory. It compares results against Python hashes, filesystem contents and an independently opened database.

- [Inventory](../benchmarks/workflows/inventory.lua) groups identical artifacts by digest across a nested directory containing spaces and Unicode.
- [Staging](../benchmarks/workflows/stage.lua) rejects a mismatched digest without publishing a directory, then extracts a verified ZIP and lists its files.
- [Import](../benchmarks/workflows/import.lua) preserves quoted CSV and leading zeros. A second batch fails on a duplicate and must leave the entire first batch unchanged.

These fixtures measure replay success. They use agent-authored scripts with known inputs. Independent model generation, blinded grading and cross-model repair rates remain unmeasured. Use the [agent trial protocol](benchmarks.md#agent-trial-protocol) for comparative claims.
