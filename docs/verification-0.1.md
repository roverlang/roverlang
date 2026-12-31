# Common runtime acceptance record

The verification target is development build `0.1.0-alpha.2`. This record covers the foundation, first operation and v0.1 scope. The 1.0 distribution and security requirements remain open. No release was published.

## Evidence by requirement

| Requirement | Check and observable result |
| --- | --- |
| Preserve Milestone 0 | [CLI tests](../tests/cli.rs) exercise help, version, hello, the selected Lua libraries, nonexecuting syntax checks, invalid source, missing scripts and exit status. CI invokes the release binary too |
| Typed first operation | [Registry](../src/registry.rs) derives input and output schemas from the handler types. [Standalone verification](../scripts/standalone.py) checks the required path, grant and example on `api fs.read --json` |
| Bounded UTF-8 read | [Read tests](../tests/read.rs) compare empty files, whitespace, CRLF, Unicode paths, bad UTF-8, oversize and missing input across all three adapters |
| Denial without disclosure | The same tests check a missing and existing resource outside the root, absent grants, traversal, prefix collisions and Unix symlinks or a Windows junction. Failures report the caller's path and stable denial. Lua checks fields through `pcall` |
| All 20 operations | [Catalog tests](../tests/catalog.rs) enumerate the discovery response, exercise success through three adapters and compare results and file effects with independent expected values. Every operation receives invalid calls. Protected operations are tried without grants |
| Commands and structured results | The CLI and standalone tests cover `eval`, `guide`, `api`, `call`, JSON stdin, structured syntax errors, unknown operations, validation, explicit grants and separate diagnostic streams |
| Failure behavior | Tests cover copy without both grants, self-copy and hard links, existing destinations, missing sources, malformed Lua values, excessive child output, separate stderr, deadlines and nonzero child status |
| Examples and isolation from the checkout | CI copies the release executable into a temporary directory, clears PATH and runs [hello](../examples/hello.lua), [filesystem](../examples/filesystem.lua) and [build](../examples/build.lua). It compares the uppercase file and parses the generated JSON inventory |
| Clean rebuild | A second clean clone on Apple Silicon passed formatting, Clippy with warnings denied, all 13 tests, the release build and the standalone check. Each shell block in the [README](../README.md) was run from that checkout |

## Offline agent task

Given a text file with two tree names on separate lines, produce a JSON inventory with an array of names and a count. In a separate temporary directory, the available files were the binary and `trees.txt`. With an empty environment and PATH, the agent used `--help`, `guide` and `api json.write --json`, then invoked `--allow-read=. --allow-write=. eval` with this Lua source.

```lua
local names = json.array()
for tree in fs.read("trees.txt"):gmatch("%a+") do
    names[#names + 1] = tree
end
json.write("result.json", {count = #names, trees = names})
```

The result was `{"count":2,"trees":["oak","birch"]}`. No packages, project files or network calls were needed. The CI harness independently uses the built-in descriptor to construct a structured file read before installing any example scripts. This demonstrates offline operation. The author already had project context, so this is not a blind model evaluation or a [RoverBench](benchmarks.md) success-rate measurement.

## Release executable measurements

The [verification workflow](https://github.com/roverlang/roverlang/actions/runs/52879552478) runs against `edb3bc5`. The startup sample measures 25 launches of the release executable with an empty Lua source, including process startup and shutdown. Host load affects timing. The values describe CI runners only.

| Runner | CPU | Bytes | Median start | Linked dependencies observed |
| --- | --- | ---: | ---: | --- |
| Linux | x86-64 | 1,657,064 | 1.392 ms | glibc, libm, libgcc_s, system loader and vDSO |
| macOS | ARM64 | 1,445,184 | 2.329 ms | libSystem, libiconv |
| Windows | x86-64 | 1,841,664 | 8.852 ms | bcryptprimitives, kernel32, ntdll, Windows synchronization API set |

All three jobs passed formatting, lint, 13 integration tests, the release hello script and the standalone examples. None required a separate Lua shared library. The Windows CRT change removed the Visual C++ redistributable DLL dependency observed in the first run. Windows ARM64, Linux ARM64 and macOS x86-64 remain unverified.

An additional local macOS process check granted a Python interpreter as a test child. The child verified a literal argument containing spaces and shell characters and absence of a parent-only environment variable. The caller received exit code 7, all 230,000 stdout bytes and all 160,000 stderr bytes separately. This was an external fixture, not a runtime dependency.
