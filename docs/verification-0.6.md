# Archive and file integrity acceptance record

Development build `0.6.0-alpha.1` adds eight operations across ZIP, TAR, GZIP and SHA-256. See the [contract](specification.md#archives-and-file-integrity) and [implementation decision](decisions/0007-archives.md).

## Evidence

The [archive tests](../tests/archives.rs) use temporary directories, raw fixtures and the public binary. The [standalone verifier](../scripts/standalone.py) exercises the release executable with an empty PATH.

| Requirement | Check |
| --- | --- |
| Adapter parity | Run all eight operations through Lua, CLI and agent JSON. Compare byte counts, binary data, hidden files, nested Unicode names, zero-length files and empty directories |
| Grants | Withhold each required grant separately. Denied calls cannot create the intended output. Source links are refused, including Windows junctions |
| SHA-256 | Compare the hash of `abc` to the known digest. Accept uppercase expected digits. Distinguish invalid syntax and a mismatched digest. All three extractors reject a mismatch before parsing |
| Format checks | Corrupt ZIP data, a TAR header and a GZIP trailer. Reject a second GZIP member. Preserve the surrounding directory inventory on rejection |
| Path safety | Refuse parent traversal in both ZIP and TAR. Cover absolute paths, drive names, alternate streams, backslashes, device aliases, duplicate and case-colliding names, file-parent conflicts, links and FIFO entries |
| Limits | Accept exactly 8 MiB of GZIP output. Reject oversized GZIP output, an oversized TAR input, two compressed ZIP files over the total budget, excessive entry counts including implicit parents and excessive depth |
| Destination behavior | Preserve an existing tree. A later invalid member leaves no destination or staging directory and does not change a sibling sentinel |
| Independent interoperability | Python builds a deflated ZIP containing all 256 byte values and serves it locally. [archive.lua](../examples/archive.lua) checks a separately supplied digest, extracts, repacks and restores the tree. Python reads the new ZIP and compressed TAR and checks the GZIP output against the original TAR |

## Reproduction

Run the [local checks](../AGENTS.md) with loopback access. The executable itself needs no Python installation or archive tool. The test harness uses Python's standard library.

## Platform results

A fresh Apple Silicon checkout passed formatting, Clippy with warnings denied, all 36 tests, the release hello script, standalone verification and all nine README shell blocks. The public catalog was checked against all 50 operation names and the eight new descriptor examples ran through the JSON adapter with local fixtures.

[CI run 52960571000](https://github.com/roverlang/roverlang/actions/runs/52960571000) verified implementation commit `f75fb78`. Each runner passed 35 integration tests, the TLS unit test and the standalone examples. The startup measurements are medians of 25 warm empty-script launches. These smoke measurements vary by runner.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| Linux x86-64 | 9,187,432 | 1.670 ms |
| macOS ARM64 | 7,396,784 | 4.285 ms |
| Windows x86-64 | 8,067,584 | 10.922 ms |

The new operations added less than 0.5 MB on each platform compared with [v0.5](verification-0.5.md). Native imports were unchanged and all builds stayed under the [15 MiB planning target](benchmarks.md). These checks cover the documented archive subset. Other architectures, adversarial concurrent file changes and cleanup after interruption remain unverified. No release was published.
