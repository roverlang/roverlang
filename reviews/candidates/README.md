# Private qualification record · 2027-01-01

**Promotion on hold.** The reviewed trust branch reached private main at cb3a884. RC2 and RC3 remain on milestone/rc2 and milestone/rc3 pending native checks. Neither candidate has a production identity or distribution approval.

## Provenance and scope

- [RC2 evidence](rc2.json) covers the runtime and package inputs at e511215. Commit 2f19a5d added the aggregate workflow and expanded disposable signing checks without changing the shipped files. The preceding build was RC1 from 600005e.
- [RC3 evidence](rc3.json) covers the revised guide and error suggestion at b0fd12d, upgraded from RC2. Commit f493e31 added benchmark evidence and expanded the separate replay. Generation of the initial cohorts used 0cdec46. No scored generation was silently replaced with a later script.
- The [RC2 workflow](https://github.com/roverlang/roverlang/actions/runs/53172929601) and [RC3 workflow](https://github.com/roverlang/roverlang/actions/runs/53174337373) could not start runners due to the organization's payment or spending-limit restriction. Run the private workflows in that order when Actions is available. Require six successful native jobs, advisory and license checks and the six-archive rehearsal. Confirm the OS and imports against the [declared baselines](../../docs/compatibility.md). A newer runner cannot establish an older minimum.
- Local tests used macOS 27.0 on Apple Silicon and Rosetta for the Intel binary. Linux ran Debian Bookworm containers on the same host, with x86-64 emulation. Separate smoke checks exercised SQLite on Ubuntu 24.04.5 with glibc 2.39. No new Windows results. Keep emulated runs separate from native coverage. The macOS 15.8.3 minimum still needs candidate verification.

## Release controls

RC2 froze the unchanged 53-operation API, error semantics and exit statuses. The private invitation channel routes to urban233 with a two-business-day acknowledgement target. A public contact is still needed before general availability. The four available packages per candidate were checked for compiler and crate notices, inventory coverage, the embedded CycloneDX 1.6 JSON against the official schema, archive integrity, predecessor rollback and rejection by the stable guard. The separate common-key rehearsal used only the available test ZIPs with a disposable P-256 key. No Windows placeholders, production enrollment or hardware signatures.

RustSec and source/license checks ran locally. Advisory and test results are time-bound engineering evidence. The [RC1 assessment](../600005e/assessment.md) remains scoped to its exact revision. Retest the full six-file stable set and independently verify the publisher identity before distribution.

## Agent evaluation

See the [50-workflow study](../../benchmarks/beta/README.md) and [four-language comparison](../../benchmarks/comparison/README.md). Sol passed 25/25 first attempts. Luna passed 19/25, below the 85% goal. All 50 passed within two attempts. Keep the 10/10 guided follow-up separate. The 151-script replay checks the 146 accepted programs plus five controls. Six additional scripts cover the comparison tasks. The larger study observed zero false successes. The comparison observed one PowerShell false success. Counts apply to the fixtures and do not establish safe execution of arbitrary code.

## Before promotion

1. Resolve the GitHub Actions account restriction. Re-run both branches, check native architecture and floor evidence, and retain the complete artifact sets.
2. Repeat a full held-out study for the Luna first-attempt target. Check native startup before accepting a performance exception.
3. Keep production signing inactive until the owner authorizes enrollment, designates custody and approval roles, establishes the independent key channel and witnesses recovery. Obtain separate sign-off for final stable packages.

## Performance

| Platform | RC2 / RC3 executable MiB | RC2 / RC3 median startup ms |
| --- | ---: | ---: |
| Linux ARM64 | 9.27 / 9.27 | 0.88 / 0.97 |
| Linux x86-64 emulated | 10.96 / 10.96 | 65.33 / 56.81 |
| macOS ARM64 | 9.07 / 9.07 | 4.54 / 10.76 |
| macOS x86-64 Rosetta | 12.04 / 12.04 | 10.62 / 38.53 |

Each build used 100 warm process launches and one initialized MCP memory sample. All executable sizes and idle samples were below 15 MiB. Both emulated Linux medians and the initial RC3 Rosetta median exceeded the 20 ms target. The Linux x86-64 result requires native confirmation. These results cannot establish a native regression.

After the builds and replays finished, [two counterbalanced repeats](mac-repeats.json) gave RC3 ARM64 medians of 4.39 and 4.21 ms, and Rosetta medians of 10.09 and 10.01 ms. Keys clean2 and clean3 identify ARM64 and intel2 and intel3 identify Rosetta. The large change with host load makes the initial macOS result unsuitable for comparing versions. No runtime optimization was inferred from these measurements.
