# Roverlang

**Write once. Roam anywhere.**

Roverlang is a cross-platform automation runtime for humans and AI agents. The goal is to ship one executable per platform with a built-in toolkit. Write a Lua script for a workflow, run a single command from a terminal, or let an agent call the same operation with structured data.

## Try the starter

**Milestone 0 · 0.1.0-alpha.1 in development.** Today the Rust host can run or check Lua 5.5 source. The automation library, permissions, JSON calls and MCP server are planned. Use only trusted scripts. This build has no resource limits or isolation guarantee.

Building requires stable Rust with Cargo and a native C toolchain. Cargo fetches dependencies on the first build. Lua is compiled into the executable.

```sh
cargo run --locked -- check examples/hello.lua
cargo run --locked -- run examples/hello.lua
```

The first command succeeds silently. The second prints `Hello from Roverlang!`. Run `cargo build --locked --release` for `target/release/roverlang` (`roverlang.exe` on Windows).

## What we are building next

Start with [the first operation](docs/roadmap.md#first-operation). A single Rust implementation of `fs.read` will power all three v0.1 entry points. These are **planned examples**.

| Caller | Read the same file |
| --- | --- |
| Lua | `local text = fs.read("notes.txt")` |
| Terminal | `roverlang fs read notes.txt` |
| Agent | `roverlang call fs.read --json '{"path":"notes.txt"}'` |

An MCP adapter will join them later. The same permission checks, results and error codes must apply to every caller.

## Project guide

| Document | What to use it for |
| --- | --- |
| [Vision](docs/vision.md) | Who benefits, design principles and scope |
| [Architecture](docs/architecture.md) | Operation registry, execution flow and module boundaries |
| [Initial decisions](docs/decisions/0001-foundation.md) | Why Rust, Lua and one executable per target |
| [Specification](docs/specification.md) | v0.1 commands, 20 operations, permissions and errors |
| [Roadmap](docs/roadmap.md) | Work sequence and acceptance criteria through 1.0 |
| [RoverBench](docs/benchmarks.md) | How to measure agent performance and portability |
| [Contributor guide](AGENTS.md) | Development commands and review checklist |

## License

Roverlang is licensed under the [BSD 3-Clause License](LICENSE). Dependencies retain their own licenses.
