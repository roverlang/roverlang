# Roverlang

**Write once. Roam anywhere.**

Roverlang is a single executable for automating files, HTTP requests, archives, processes and SQLite databases. Write a Lua workflow, call an operation from your shell or let an AI agent discover the same 53 operations over JSON or MCP. The Rust executable includes Lua 5.5 and SQLite 3.55.0. Running a workflow requires no package installation.

**Pre-release · 1.0.0-rc.4** — Build from source for evaluation. The [RC3 native run](https://github.com/roverlang/roverlang/actions/runs/53184176342) passed on Linux, macOS and Windows on both x86-64 and ARM64, including 151 script replays per target. Check the CI result for the RC4 commit you build. Production signing remains unprovisioned. CI archives use disposable keys and are unsuitable for production. See the [release notes](docs/rc4.md) and [platform support](docs/compatibility.md#candidate-targets).

**RC4 is blocked.** In [200 workflow trials](benchmarks/beta/README.md#rc4-generation-and-repair), Luna passed 90/100 and Sol 100/100 on the first attempt. All 200 passed within three attempts. The independent grader caught 15 cases in which a generated script exited successfully with an incorrect result. Check the returned values and effects before acting on them.

[Quick start](#quick-start) · [Agent workflows](#run-a-reusable-workflow) · [MCP](#connect-an-mcp-client) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)

## Quick start

Build from a checkout using Rust 1.100.1, Cargo, a native C toolchain and CMake. The first build downloads dependencies. Run these commands from the repository root in a POSIX shell. On Windows use `target/release/roverlang.exe`.

```sh
cargo build --locked --release
target/release/roverlang check examples/hello.lua
target/release/roverlang run examples/hello.lua
target/release/roverlang guide
target/release/roverlang api --compact
target/release/roverlang api fs.read --json
```

The hello script prints `Hello from Roverlang!`. To see an agent call with minimal authority, grant one operation and read access to the examples directory.

```sh
target/release/roverlang --allow-op=fs.read --allow-read=examples call fs.read --json '{"path":"examples/hello.lua"}'
```

**Run trusted scripts only.** An operation filter limits the catalog. Resource grants control access. A child process runs with the operating system user's authority. See [trust boundaries](docs/hardening.md) before granting access.

Start with `api --compact` for signatures and request a full schema before choosing grants. See the [agent cookbook](docs/cookbook.md) for a read-only duplicate audit and the [benchmark](benchmarks/beta/README.md) for model results.

Use `check FILE --json` for preflight diagnostics, including line numbers and repair hints. The check is silent on success in text mode. The [guide example](examples/guide.lua) exercises every module with disposable fixtures via `python3 scripts/guide.py`. See [local verification](AGENTS.md) for a macOS linker troubleshooting note.

## One file, three interfaces

Read the same source from Lua, the terminal and a structured agent call. The grant belongs to the invocation, so no script can widen it.

```sh
target/release/roverlang --allow-read=examples eval 'print(fs.read("examples/hello.lua"))'
target/release/roverlang --allow-read=examples fs read examples/hello.lua
target/release/roverlang --allow-read=examples call fs.read --json '{"path":"examples/hello.lua"}'
```

The terminal writes the exact UTF-8 bytes. Lua's `print` adds a newline. A structured call returns one JSON object. Remove the grant to see `PERMISSION_DENIED` and exit status 1.

## Run a reusable workflow

Supply structured data on stdin and put literal arguments after `--`. The [example](examples/workflow.lua) reads `rover.input()` and `arg[1]`, then submits a single `rover.result`.

```sh
printf '%s' '{"count":3}' | target/release/roverlang run examples/workflow.lua --input-json - -- staging
```

Expect `{"result":{"count":3,"target":"staging"},"success":true}`. A later script failure discards the staged result. It cannot undo completed effects. See [workflow data](docs/specification.md#workflow-data) and [migration notes](docs/compatibility.md).

## Preview a file change

Use `--dry-run` with a JSON call to check an operation before changing files. This example creates a temporary directory, previews a write and checks that no file appeared.

```sh
work=$(mktemp -d)
target/release/roverlang --allow-write="$work" --dry-run --audit call fs.write --json "{\"path\":\"$work/demo.txt\",\"text\":\"hello\"}"
test ! -e "$work/demo.txt"
rmdir "$work"
```

Look for `dry_run: true` in the result. The audit event on stderr contains the operation, effect description, mode and outcome. Keep stdout private because ordinary results can contain sensitive data. The [preview contract](docs/specification.md#dry-runs) covers `fs.write`, `json.write`, `fs.copy` and `fs.move`.

## Connect an MCP client

Use the release executable as a local stdio server. For clients that use `mcpServers`, replace both absolute paths below with your own. Choose a directory safe for the client to read. Omit the read flag to start with no host grants.

```json
{
  "mcpServers": {
    "roverlang": {
      "command": "/absolute/path/to/roverlang",
      "args": ["--allow-op=fs.read", "--allow-op=time.format", "--allow-read=/absolute/path/to/project", "--audit", "mcp"]
    }
  }
}
```

Ask the client to list tools and call `time.format` with `{"milliseconds":0}`. Expect `1970-01-01T00:00:00Z`. Only `fs.read` and `time.format` are advertised. A call to an unlisted tool such as `fs.write` returns the unknown-tool error. See the [stdio contract](docs/specification.md#mcp-over-stdio) for framing, cancellation and limits.

## Find files and manage temporary work

Inspect the source tree using just a read grant. Patterns use forward slashes and results are relative to the selected root. Quote the pattern to keep your shell from expanding it first.

```sh
target/release/roverlang --allow-read=src fs walk src
target/release/roverlang --allow-read=src fs glob '**/*.rs' src
target/release/roverlang --allow-read=src call fs.glob --json '{"pattern":"**/*.rs","root":"src"}'
```

[The tree example](examples/tree.lua) creates a temporary directory, moves a file, checks the inventory and removes just that subtree. Run it in an empty scratch directory so the grants cover only that directory.

```sh
repo="$PWD"
scratch=$(mktemp -d)
(
    cd "$scratch" || exit 1
    "$repo/target/release/roverlang" --allow-read=. --allow-write=. --allow-delete=. run "$repo/examples/tree.lua"
)
```

Expect `["sample.txt"]`. Temporary entries persist until removed. Moves refuse to replace a destination. Recursive deletion requires both a delete grant and an explicit `true` argument. See [filesystem semantics](docs/specification.md#filesystem-trees) before using it on real data.

## Build a report in a temporary directory

This walkthrough keeps output separate from your checkout. The [filesystem example](examples/filesystem.lua) writes uppercase text. The [build example](examples/build.lua) creates a deterministic file inventory and includes the host OS and architecture.

```sh
repo="$PWD"
work=$(mktemp -d)
(
    cd "$work" || exit 1
    mkdir src
    printf 'hello\n' > notes.txt
    printf 'abc' > src/release.txt
    "$repo/target/release/roverlang" --allow-read=. --allow-write=. run "$repo/examples/filesystem.lua"
    "$repo/target/release/roverlang" --allow-read=. --allow-write=. run "$repo/examples/build.lua"
    "$repo/target/release/roverlang" --allow-read=out json read out/report.json
)
```

To verify all examples with a standalone copy and empty PATH, run `python3 scripts/standalone.py` after the release build. Python is only a test harness.

## Watch a child process

Use the built executable as a portable test program. The [Lua example](examples/process.lua) reads its path from one approved variable. Execution requires its own grant.

```sh
export ROVER_EXE="$PWD/target/release/roverlang"
"$ROVER_EXE" --allow-env=ROVER_EXE --allow-exec="$ROVER_EXE" run examples/process.lua
"$ROVER_EXE" --allow-exec="$ROVER_EXE" process run "$ROVER_EXE" '{"args":["--version"],"stream":true}'
```

Look for `roverlang 1.0.0-rc.4` on the script's stdout and JSON progress events on stderr. When capturing output, drain both streams concurrently. Grant execution only to trusted programs. See the [process contract](docs/specification.md#process-execution) for limits and timeout behavior.

## Fetch JSON and download a file

The [HTTP example](examples/http.lua) requests a JSON manifest, checks the response status, downloads a binary artifact and compares the byte count. Try it without contacting an external service. The standalone verifier starts a temporary server on the loopback interface and checks the downloaded bytes.

```sh
target/release/roverlang api http.request --json
target/release/roverlang api http.download --json
python3 scripts/standalone.py
```

For GET and HEAD, prefer `--allow-net-read=https://api.example.org`. For other methods, grant one origin with `--allow-net=https://api.example.org`. This permits **every path and supported method** at that origin. Downloads also require `--allow-write=DIR`. See the [HTTP contract](docs/specification.md#http-and-downloads) for a REST example, redirect behavior and response limits.

## Turn CSV into a report

The [data example](examples/data.lua) reads quoted CSV from a string, checks the identifiers against a YAML rule and selects a region from TOML. It converts the timestamp to UTC and prints a JSON report. No grants are needed.

```sh
target/release/roverlang run examples/data.lua
target/release/roverlang yaml decode 'items: [one, two]'
target/release/roverlang call time.parse --json '{"text":"1970-01-01T01:00:00+01:00"}'
```

The first command preserves the leading zeroes in the identifier and the Unicode label.

```json
[{"id":"001","label":"雪","label_base64":"6Zuq","utc":"2024-02-29T00:00:00Z"}]
```

The other commands return an object containing two items and the Unix timestamp `0`. See the [data format contract](docs/specification.md#data-formats-and-time) for supported values, limits and errors.

## Package and verify a directory

Try a ZIP round trip in a temporary directory. The source and destination need separate grants. Each output must be new.

```sh
bin="$PWD/target/release/roverlang"
work=$(mktemp -d)
(
    cd "$work" || exit 1
    mkdir src
    printf 'abc' > src/message.txt
    "$bin" --allow-read=src --allow-write=. zip create src bundle.zip
    digest=$("$bin" --allow-read=. hash sha256 bundle.zip)
    "$bin" --allow-read=. --allow-write=. zip extract bundle.zip restored "$digest"
    "$bin" --allow-read=restored hash verify restored/message.txt ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
)
```

Expect a ZIP byte count, `3` extracted bytes and `true`. For downloaded artifacts, supply a digest from a trusted source. The [archive example](examples/archive.lua) verifies a loopback download, then builds ZIP and compressed TAR files. Run it with the standalone verifier above. See the [archive contract](docs/specification.md#archives-and-file-integrity) for limits and unsupported formats.

## Persist tasks with SQLite

The [SQLite example](examples/sqlite.lua) creates a task, demonstrates rollback after a duplicate insert and marks the task done. A separate read-only process then finds that task with a bound parameter. Run this in a fresh directory so the example can create its own table.

```sh
repo="$PWD"
work=$(mktemp -d)
(
    cd "$work" || exit 1
    "$repo/target/release/roverlang" --allow-db-read=tasks.db --allow-db-write=tasks.db run "$repo/examples/sqlite.lua"
    "$repo/target/release/roverlang" --allow-db-read=tasks.db call sqlite.query --json '{"path":"tasks.db","sql":"SELECT id, done FROM tasks WHERE id = ?","params":[1]}'
)
```

The second command returns one record with `id` and `done` both equal to `1`. Each database grant names an exact file. Mutations need both grants. Use a private, trusted directory and keep it separate from general write grants. See the [SQLite contract](docs/specification.md#sqlite-persistence) for accepted SQL, parameter types and limits.

## Project guide

| Document | What to use it for |
| --- | --- |
| [Vision](docs/vision.md) | Who benefits, design principles and scope |
| [Architecture](docs/architecture.md) | Operation registry, execution flow and module boundaries |
| [Initial decisions](docs/decisions/0001-foundation.md) | Why Rust, Lua and one executable per target |
| [Specification](docs/specification.md) | RC4 commands, 53 operations, permissions and errors |
| [Roadmap](docs/roadmap.md) | Work sequence and acceptance criteria through 1.0 |
| [0.10–0.13 verification](docs/verification-0.10-0.13.md) | Model trials, advanced workflows, resilience and six-platform measurements |
| [0.9.x verification](docs/verification-0.9.x.md) | Regression fixes, script inputs, cross-platform contracts and packaging |
| [v0.9 acceptance record](docs/verification-0.9.md) | Resource limits, audit output, cancellation, dry runs and residual risks |
| [v0.8 acceptance record](docs/verification-0.8.md) | MCP client tests, cancellation and RoverBench results |
| [v0.7 acceptance record](docs/verification-0.7.md) | SQLite transactions, rollback and isolated deployment |
| [v0.6 acceptance record](docs/verification-0.6.md) | Archive round trips, integrity failures and extraction limits |
| [v0.5 acceptance record](docs/verification-0.5.md) | Round trips, malformed inputs and portable reports |
| [v0.4 acceptance record](docs/verification-0.4.md) | Network policy, TLS, download integrity and portability |
| [v0.3 acceptance record](docs/verification-0.3.md) | Live output, child cleanup and portability checks |
| [v0.2 acceptance record](docs/verification-0.2.md) | Filesystem fixtures and portability checks |
| [v0.1 acceptance record](docs/verification-0.1.md) | Evidence for each milestone requirement and platform measurements |
| [RoverBench](docs/benchmarks.md) | How to measure agent performance and portability |
| [Advanced workflows](benchmarks/advanced/README.md) | REST synchronization, backup, reporting and rollback |
| [Agent trials](benchmarks/beta/README.md) | Generation, repairs and offline replay |
| [Language comparison](benchmarks/comparison/README.md) | Paired trials with Python, Bash and PowerShell |
| [Contributing](CONTRIBUTING.md) | Issue reports, changes and local checks |
| [Verification](AGENTS.md) | Complete maintainer checklist |

## License

Roverlang is licensed under the [BSD 3-Clause License](LICENSE). Dependencies retain their own licenses.
