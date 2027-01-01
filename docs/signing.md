# Publisher key custody and signing

**Inactive.** Require the owner to designate a custodian, a separate release approver, a recovery contact and an authenticated fingerprint channel. Record names and acceptance privately. Never place device handles, credentials or private keys in the repository, CI, backup bundles or release folders. Test keys have no production authority.

## Enrollment option for a dedicated Mac

1. Use a patched, encrypted Mac, a dedicated local user and a reviewed checkout. Keep the machine separate from builds. Restrict interactive access, including enrolled biometrics and the device passcode, to the custodian. Check the code and compiler before running the following commands. Do not run enrollment until the owner selects this device.

   ```sh
   swiftc scripts/publisher.swift -o publisher
   ./publisher status
   ./publisher enroll
   ```

2. Enrollment reserves `~/Library/Application Support/RoverlangPublisher` once. It stores a device-bound handle with restricted permissions and the public PEM. Protect that directory. If enrollment fails, inspect the partial state before any recovery. Never replace an existing identity automatically.
3. Have the approver independently compute `openssl pkey -pubin -in publisher.pem -outform DER | openssl dgst -sha256` and compare the complete digest directly with the custodian. Verify command success. Register the fingerprint, public PEM, device identifier, purpose, activation date and recovery contacts in an authenticated channel independent of artifact storage. Keep an offline public copy. Reject any unregistered fingerprint.
4. Witness a canceled prompt and a successful hardware signature on an approved stable package in quarantine. Verify from a second machine. Record the results before first distribution. Do not enrol a new key just to retry a failed signing operation.

## Signing ceremony

Use Python 3.11+ and OpenSSL. The release approver checks the immutable source revision, clean native jobs, security disposition, notices, extracted version and architecture for all six final unsigned ZIPs. Require a stable 1.0.0 build. Never rename RC1. The approval record contains the revision, build IDs, reviewer and timestamp and an authenticated SHA256SUMS containing six sorted lines of lowercase SHA-256, two spaces, basename and LF. Transfer it separately from the ZIPs. A file supplied alongside an untrusted build is insufficient.

1. With only approved ZIPs in a new private directory, use the reviewed stable checkout to run `python3 scripts/release_set.py prepare FOLDER APPROVED_SUMS`. It checks all six hashes, stable lockfile, project license, inventories and notices before writing any manifests.
2. On the offline Mac, for each approved file run `./publisher sign FOLDER/NAME.zip APPROVED_DIGEST REGISTERED_PIN`. Obtain both values from the authenticated records. Check the name and digest and approve only the expected OS prompt. Each invocation signs one manifest and refuses to replace an existing signature. The low-level signer checks one file and relies on the separate six-file approval. Stop on any mismatch.
3. Have the approver run `python3 scripts/release_set.py verify FOLDER APPROVED_SUMS --key publisher.pem --pin REGISTERED_PIN` with a separate trusted checkout. Recheck signatures after transfer. Retain the approval, fingerprints, signed manifests, signatures, verification output and release time. Keep partial sets quarantined. Publication needs separate authorization.
4. For one downloaded archive use the independently authenticated PEM and verifier as described in [rehearsal](rehearsal.md). Confirm the expected version first. Rehearsal keys are never acceptable.

## Rotation, loss and response

Review access before every release and upon staffing changes. For planned rotation, enroll a new device separately, validate the new pin with the approver, announce the transition through the established channel and retire the old device after recording the cutoff. Keep historical public keys and dated release records.

On device loss, suspected compromise or unexpected prompts, freeze publication, close access, notify the recovery contact and quarantine all unconfirmed builds. Revoke the pin through the independent channel, record the affected interval and check historical hashes against approvals. A detached signature alone cannot signal revocation. Re-establish trust through the owner and approver on a clean device. Rebuild, verify and sign affected releases again. Never restore the handle on another Mac or fall back to a test key. Rehearse this procedure before activation.
