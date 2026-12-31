# Data processing acceptance record

Development build `0.5.0-alpha.1` adds 14 operations across six modules. See the [specification](specification.md#data-formats-and-time) and [implementation decision](decisions/0006-data.md).

## Evidence

[Format fixtures](../tests/formats.rs) exercise successful round trips and explicit failures. [Catalog tests](../tests/catalog.rs) invoke every new operation through Lua, direct commands and structured calls, check the results and reject extra arguments. Clock reads are checked against the host time at invocation.

| Requirement | Check |
| --- | --- |
| CSV | Preserve leading zeroes, Unicode, commas, multiline quoted fields, doubled quotes, empty fields and NUL. Refuse mismatched widths, malformed quotes, bare CR and field overflow |
| YAML | Read block lists and multiline text. Round-trip nested mappings, string keys, nulls and signed integer boundaries. Reject duplicate keys, multiple documents, non-string keys, anchors, tags, nonfinite floats, out-of-range integers and excessive depth |
| TOML | Round-trip nested objects, empty containers and arrays of tables. Reject bad syntax, duplicate keys, overflowing integers, native datetimes, nonfinite values, non-object roots and nested nulls |
| Regex | Check Unicode classes, empty match sets, zero-width matches and literal dollar signs. Reject invalid patterns, excess pattern length and output growth |
| Encoding | Round-trip empty strings, NUL, Unicode and CRLF with both codecs. Reject invalid padding, trailing bits, odd hex length, invalid digits, invalid UTF-8 and oversized output |
| Time | Round-trip UTC year boundaries, negative milliseconds and leap day. Check offset normalization. Reject impossible dates, arbitrary separators, missing offsets, leap seconds, finer precision and out-of-range milliseconds |
| Standalone example | [data.lua](../examples/data.lua) uses all six modules without grants. The [verifier](../scripts/standalone.py) compares the JSON report with independent expected values in an empty-PATH directory |

## Reproduction

Run the [local checks](../AGENTS.md). Local loopback access is needed for the previous HTTP milestone. The new format tests use no services. All 42 operation names were checked against the public catalog. Each new descriptor's example was executed through `call` on a release build.

## Platform results

An independent Apple Silicon clone passed formatting, Clippy with warnings denied, all 31 tests, the release hello script, standalone verification and all eight README shell blocks.

[CI run 52956154050](https://github.com/roverlang/roverlang/actions/runs/52956154050) passed on implementation commit `627b03e`. Each runner executed 30 integration tests, the TLS unit test and the release executable in an isolated directory. The warm startup sample is the median of 25 empty-script launches. These smoke measurements vary with the runner.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| Linux x86-64 | 8,759,400 | 2.070 ms |
| macOS ARM64 | 7,026,128 | 3.404 ms |
| Windows x86-64 | 7,584,256 | 11.022 ms |

Imports remained the same as [v0.4](verification-0.4.md). The new modules added about 1.9–2.3 MB per executable. All three builds remain below the [15 MiB planning target](benchmarks.md). Other OS and architecture combinations remain unverified. These tests cover the documented subset of each format. They do not establish full standards conformance or comparative benchmark results. No release was published.
