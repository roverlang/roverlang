# 1.0.0-rc.2 · Distribution rehearsal

Private evaluation under the [RC1 trust model](rc1.md). The [v1 interface](compatibility.md) is frozen. No new grants or operations. Read [private reporting guidance](../SECURITY.md) before sharing results.

- Every ZIP contains `sbom.cdx.json` in [CycloneDX 1.6](https://cyclonedx.org/docs/1.6/json/) format. The executable hash binds this inventory to one target. Cargo package URLs and registry archive checksums include normal and build dependencies. These are resolved sources, not proof of linkage. Native components inside crates are covered by the [attribution review](third-party-review.md). Compiler and OS libraries are tracked separately.
- Pin rustc 1.100.1 for candidate builds and compare the four Rust attribution files to reviewed SHA-256 values. Python 3.11+ is required for verification only.
- Each native job builds the prior revision, exercises an offline install and upgrade and restores the predecessor byte for byte. Rollback includes an API check. This covers idle installations. Stop running processes before replacing or restoring an executable.
- After verifying the private workflow and its artifacts, collect the six test ZIPs in DIRECTORY. Supply their independently checked SHA-256 lines sorted by filename in SUMS. Run `python3 scripts/rehearse_set.py DIRECTORY SUMS`. This exercises the stable manifest preparation and verification functions on temporary copies. It retains candidate names and checks that every archive fails stable inspection. The test key is destroyed with the temporary directory.

The [separate assessment](https://github.com/roverlang/roverlang/blob/cb3a884/reviews/600005e/assessment.md) remains scoped to RC1. Real stable artifacts, owner approvals, hardware custody and independent verification of the publisher fingerprint remain prerequisites for production. The [custody policy](signing.md) remains inactive.
