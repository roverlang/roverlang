# RC1 security review

## Scope and trust

This is a maintainer-side review of defensive controls, dependency advisories and packaging. It is not independent certification. The supported model is trusted script authors, protected inputs to the launcher, and separate execution identities when isolation is required. The same host grants apply to every tool caller on one MCP connection. Use a new process per trust boundary. See [operating limits](hardening.md) and [reporting](../SECURITY.md).

## Qualification record

| Control | Enforcement and evidence |
| --- | --- |
| Operation selection | Exact registered names selected by the host. The registry checks selection before validation and effects. The MCP session uses a filtered catalog for both discovery and calls. See tests/security.rs and tests/mcp.rs |
| Resources | Operation selection cannot create a resource grant. Directory handles, separate database access checks, restricted SQL, exact executable grants and explicit origins remain in force. See tests/tree.rs, tests/sqlite.rs, tests/process.rs and tests/http.rs |
| HTTP | The GET and HEAD grant is separate from the broader origin grant. Same-origin redirects retain their method. An origin can receive sensitive data in a URL or header. Enforce address and egress policy at the host |
| Confidentiality | Audit events use registry metadata. Error serialization strips arbitrary data in audit mode. Successful results may intentionally contain secrets. Exercise synthetic markers through scripts/hardening.py, tests/security.rs and the packaged MCP session |
| Resource exhaustion | Byte, node, VM, output and queue budgets, deadlines and cancellation are covered by scripts/resilience.py, scripts/hardening.py and tests/mcp.rs. Native code and child processes still need external supervision |
| Packaging | Only tracked distribution documents and examples are selected. Detached signatures and exact archive checks run before extraction. Negative tests change the archive and manifest independently. A disposable key proves only test consistency |
| Dependencies | cargo-audit 0.23.0 with warnings denied reported no matches or warnings across 231 locked dependencies against RustSec snapshot 013a20c60ebd033bb2a202ec0b133343eb0e54df on 2027-01-01. No advisory exclusions. Repeat against current data in CI |

The [RustSec database](https://rustsec.org/) check covers known Rust package advisories. It cannot certify bundled C sources, OS components or the build host. Keep upstream Lua, SQLite, TLS and compression notices under review. The lockfile inventory and per-platform license bundles are inputs to distribution review.

## Stable release holds

- Confirm an independently reachable private reporting contact, triage ownership and response policy. Private collaborators currently use the owner contact established during access provisioning.
- Verify minimum OS and system-library versions on the intended support floor. Current hosted runner coverage does not determine the minimum.
- Recheck the [reviewed notices](third-party-review.md) on the final builds. Obtain the [independent assessment](independent-review.md), activate [publisher custody](signing.md) and confirm distribution scope and the independent public-key channel. Do not publish the rehearsal packages.
- Recheck the latest dependency data and review any material changes after qualification. Repeat native testing if executable code, package inputs or grants change.
