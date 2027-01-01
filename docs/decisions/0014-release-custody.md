# 0014 · Separate build, approval and signing

Proposed for 1.0.0. No production identity has been registered. A passing build cannot authorize publication. CI holds read-only repository permission and disposable rehearsal keys. Keep production credentials and the authenticated record of approved hashes off the build system.

Use the existing detached one-entry SHA-256 manifest format. A custodian signs the exact bytes with P-256/SHA-256 (DER signature). The trusted identifier is the lowercase SHA-256 of DER SubjectPublicKeyInfo. Verification uses a separately obtained public key. The signature authenticates the archive name and bytes. The release record must separately bind source, approvals and date. Platform installer signing, notarization and update freshness are separate requirements.

A single-owner option uses a device-bound [Apple Secure Enclave](https://developer.apple.com/documentation/security/protecting-keys-with-the-secure-enclave) key with an interactive approval for each artifact. This accepts the risk of losing signing continuity with the device. An organization requiring shared control or recovery should choose a managed non-exportable key before enrollment. This decision provides no automated fallback. See the [custody procedure](../signing.md).
