# HTTP and downloads acceptance record

Development build `0.4.0-alpha.1` adds two operations to the shared catalog, bringing the total to 28. See the [contract](specification.md#http-and-downloads) and [implementation decision](decisions/0005-http.md).

## Evidence

| Requirement | Check |
| --- | --- |
| HTTP and adapter parity | [Loopback tests](../tests/http.rs) compare status, repeated headers, UTF-8 response text and downloaded bytes through CLI, Lua and agent JSON. All three deny both operations without network permission |
| REST | Echo the method, custom header and Unicode body for POST, PUT, PATCH and DELETE. Check HEAD, HTTP 404 as data, and a redirect returned unchanged for POST |
| Network policy | A second listener receives no connection for a different port, missing write permission or a cross-origin redirect, even when both origins have grants. Reject malformed grants, Host overrides and newline injection |
| Redirects | Resolve a relative Location, stop a redirect loop, refuse origin changes and ignore an unusable environment proxy |
| HTTPS | [TLS fixture](../src/stdlib/http/tests.rs) generates a fresh self-signed certificate. The default client rejects it without disclosing the query token. The same server succeeds with a test-only trust anchor |
| Limits | Verify exact and excessive chunked body sizes, excessive declared size, invalid UTF-8, invalid budgets and a slow server exceeding the one-second timeout |
| File integrity | Refuse HTTP 404, partial content, broken chunk framing, premature EOF, overflow and accidental overwrite. Confirm missing files stay absent, existing bytes survive failures and explicit replacement saves exact binary bytes |
| Standalone executable | [Verifier](../scripts/standalone.py) starts a loopback fixture and runs [http.lua](../examples/http.lua) from a temporary directory with an empty PATH. It checks the returned count and all three bytes including NUL and non-UTF-8 data |

## Clean checkout

Run the [local checks](../AGENTS.md) with loopback access. The fixtures need no Internet service. The test server and certificate generator are development tools. No certificate, key or external server is required at installation.

A fresh Apple Silicon checkout passed formatting, Clippy with warnings denied, 24 integration tests, one TLS unit test, the release hello script, standalone verification and all seven README shell blocks. A separate local endpoint checked the JSON content type and payload from the specification's Lua example and returned HTTP 201. The script decoded the expected identifier.

## Platform results

[CI run 52952331369](https://github.com/roverlang/roverlang/actions/runs/52952331369) passed on implementation commit `9e26440`. Every runner executed all 25 tests, the release hello script and the standalone examples. Times are medians of 25 warm empty-script launches. These smoke measurements do not establish full RoverBench performance.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| Linux x86-64 | 6,415,416 | 1.442 ms |
| macOS ARM64 | 5,144,752 | 3.686 ms |
| Windows x86-64 | 5,344,768 | 10.711 ms |

The HTTP stack increases size by about 3.4–4.7 MB relative to [v0.3](verification-0.3.md). Each binary remains below the [15 MiB planning target](benchmarks.md). Imports show native platform libraries only. Windows adds the system socket library ws2_32.dll. No external Lua, TLS or Visual C++ redistributable DLL was needed. Additional CPU and OS combinations remain unverified.

Tests use controlled local endpoints. They do not measure public Internet interoperability, constrain DNS resolution to particular addresses or prove the integrity of bodies delimited solely by EOF. No release was published.
