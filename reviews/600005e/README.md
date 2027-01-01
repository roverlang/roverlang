# Private RC1 assurance record · 2027-01-01

Read the [separate assessment](assessment.md) for the disposition of 600005e43dac7baec36a78cf53fdcf2a06397211. A fresh Codex CLI 0.180.0 session using gpt-6.2-sol ran read-only with memory, subagents and web search disabled. Only local link destinations and the private log reference were adapted for this repository. This is AI engineering review. There is no human certification, legal clearance, risk acceptance or authorization to publish.

[CI](ci.json) records eight successful jobs. The local macOS ARM64 clean-checkout run passed 58 Rust tests, package checks, hardening, 101 script replays and upgrade and rollback against 0.13.0. [RustSec](rustsec.json) records the advisory snapshot. [Archive hashes](archive-hashes.json) lists target, dependency count and ZIP SHA-256 for the private test packages.

## Follow-up by the implementer

- **Production custody remains inactive by owner decision.** Tooling only. The Swift tool compiled and refused RC input. A disposable CryptoKit signature verified with OpenSSL and both computed the same SPKI fingerprint. There was no hardware enrollment, presence challenge, recovery exercise or production signature.
- **Package evidence improved after review.** From this checkout run `python3 reviews/600005e/recheck.py DIRECTORY` with Rust 1.100.1, rust-docs and OpenSSL. The directory must contain the six original test ZIPs. All six matched the recorded digests, crate attribution and compiler originals. The stable inspection refused every RC. Temporary copies passed the release-set signature verifier with one disposable P-256 identity. No original ZIPs or signatures changed.
- **Stable hold remains.** Repeat against final upstream inputs and native stable builds. Exercise the complete prepare, approval, hardware signing, independent verification and recovery process when authorized. Assign owners and retest findings before promotion. The RC test cannot establish production readiness.

The record lives outside the packaged documentation to preserve the exact scope of the reviewed artifacts.
