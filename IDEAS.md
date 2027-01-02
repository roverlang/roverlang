# Ideas for a possible restart

Notes from a design review on 2027-01-02, when the project was paused at 1.0.0-rc.3. Nothing here is implemented unless it says so. Measurements are from one macOS ARM64 machine.

## Why the project is paused

The engineering held up in review, but the audience did not. Roverlang cannot rival Python for agent use: Python is preinstalled in most agent sandboxes, models are fluent in it, and its libraries cover almost any task. As a standalone language the realistic impact is a niche, and a single maintainer cannot carry a language, an operation library and a release process at once.

The most promising way back is at the end of this file: offer the operations and grants as a layer for someone else's sandboxed language instead of as a rival language.

## What worked

- One operation registry that generates schemas, examples and error codes for Lua, the CLI, JSON and MCP.
- Deny-by-default grants held by the host, and filesystem access through pinned directory handles. Symlink and `..` escapes were refused in every probe.
- A single 9.5 MB executable with about 5 ms startup and no runtime dependencies.
- The agent trial harness: generation, repair, replay and false-success counting across models and languages.

## Known problems at the pause

| Problem | Evidence |
| --- | --- |
| Hard-coded 8 MiB cap on read, copy, download and archives | Roverlang cannot copy or zip its own executable |
| Script budget of about ten million VM instructions and 60 seconds | A 20-million-iteration loop fails at once, while `process.run` accepts a 3,600-second timeout |
| The 60-second deadline is cooperative | A pathological `string.find` pattern ran past 100 seconds |
| False successes in agent-written scripts | RC4 trial: 15 in 1,099 cases, ten from an empty Lua table encoding as `{}` instead of `[]` |
| A child process has the user's full authority | By design; grants end at `process.run` |
| Catalog gaps | No binary read or write, append, sleep, child stdin or working directory, or hashing of a string |
| No outside review by a person, no signed releases, no verified minimum OS versions | See the roadmap's open 1.0 checklist |

## A sharper vision

> One binary that replaces Bash and PowerShell for automation, safe enough to hand to an AI agent.

The rival is shell glue, not Python. In the four-language trial Roverlang and Python both passed 6 of 6 first attempts, Bash and PowerShell 4 of 6, and PowerShell produced the only false success and needed 1.4 seconds per case.

Places this fits, all on the same core:

1. The tool a coding agent uses instead of a shell, identical on Windows, macOS and Linux.
2. Build, release and setup scripts checked into a repository, with nothing to install first.
3. Narrowly granted automation jobs and MCP servers.
4. Later, governed automation in companies.

## Design changes worth making

### Remove the blockers first

- Stream large files and HTTP bodies instead of buffering 8 MiB.
- Make budgets host-configurable with safe defaults.
- Add a watchdog that ends the process at the deadline. Both interpreters tested need it.
- Give `process.run` stdin, a working directory and grants that can restrict arguments.

### Make success hard to fake

- A script declares its input and output schema in a header and returns its result. The runtime validates both.
- Use the schema to encode an empty table as `[]` where an array is expected.
- Add `fail(code, message)` so a deliberate refusal differs from a crash.
- Reject a local or loop variable that hides a module name at check time.
- Write errors as repair instructions, naming the exact missing grant outside audit mode.

### Plan, then apply

Only four operations support `--dry-run`. Design every mutating operation as plan plus apply, so any script can emit its intended effects for approval before anything changes.

### Grants

- Let a script declare the grants it needs, and have `check` report them.
- Finer grain: single files, URL path prefixes.
- An OS sandbox (Landlock, Seatbelt, AppContainer) is the only full answer to child processes and interpreter bugs. It is months of per-platform work. Cheaper steps first: state the boundary plainly, need `process.run` less, and recommend a container for untrusted scripts. Linux Landlock alone would be the first optional hardening.

### Scripts over MCP

Expose three MCP tools (search the API, check a script, run a script) next to or instead of 53 separate tools. One script replaces many round trips.

## The language question

Most recorded agent failures are Lua traps, not an inability to write Lua. The stronger model passed 25 of 25 first attempts. Whether Python syntax would raise first-attempt rates was never measured.

Options considered:

| Option | Assessment |
| --- | --- |
| Keep Lua, fix the traps | Days of work. The default choice until a measurement says otherwise |
| Translate Python syntax to Lua | Rejected. The languages differ on indexing, truthiness, string length, `nil` in tables and equality, so a translation runs and gives wrong answers |
| Own interpreter for a strict Python subset | Feasible with a reused parser and differential tests against CPython, but broad and permanent work |
| Starlark (`meta/starlark-rust`) | Works, but lacks `try`/`except`, `while` and f-strings |
| JavaScript through a small engine | A real language with no dialect gap. Not tested |
| Monty (`pydantic/monty`) | Closest fit. See the spike below |

### Monty spike, 2027-01-02

A throwaway adapter embedded Monty 1.7.0 behind an optional feature and bound all 53 operations through the registry. The code is not in this repository.

- **Worked:** built first try; grants held in 30 checks; `[]` and `{}` stay distinct; startup unchanged at about 5 ms; correct line numbers in errors.
- **Natural Python often failed:** 2 of 6 naturally written programs ran unmodified, all 6 after small edits. Gaps included custom exception classes, `sys.exit`, `read_text(encoding=...)` and operation calls inside `sorted(key=...)`. Of 75 common idioms, 37 passed on 1.7.0 and 52 on 1.8.0-beta.4.
- **Limits:** 3 of 58 abuse cases overran a 2-second deadline; a watchdog stopped all three. One case reached 657 MB under a 64 MB limit.
- **Cost:** the binary grew from 9.5 MB to 20.3 MB with 104 added crates, and three more licence types need approval.

Conclusion at the time: keep Lua, and repeat the spike when Monty 1.8 is stable. The programs were ported by hand, so the 2 of 6 figure is indicative and not a model trial.

## Scope rule for new operations

Admit an operation only if it is common in glue tasks, painful or inconsistent in a shell, expressible as a clear grant, and testable deterministically. Everything else goes through MCP or an approved program.

Steer by coverage, not by count: collect real shell commands from agent sessions and CI scripts, measure the share Roverlang can do without `process.run`, and add what raises that share most.

## Ecosystem

Build, in order:

1. Prebuilt binaries with checksums, then an install script, Homebrew, winget or Scoop and a setup action for CI.
2. Agent integrations: documented MCP setup, an Agent Skill with the known pitfalls.
3. A cookbook of reviewed single-file recipes, plus local modules.
4. Calling tools on other MCP servers under an explicit grant such as `--allow-mcp=NAME`, so the MCP ecosystem becomes the library.
5. A script test runner built on fixtures and dry runs.
6. RoverBench as a public benchmark for agent automation.

Do not build a package registry, native plugins or a hosted service.

## Enterprise needs, if it ever comes to that

- Grants from an administrator's policy file instead of flags, with denials a user cannot override.
- A durable audit trail with script hash and grant set.
- Running only approved or signed scripts.
- Proxy and corporate certificate support. HTTP currently disables proxies.
- Secrets from the OS keychain or a vault.
- Older operating systems and offline installation.
- More than one maintainer and a support offer. No code fixes this.

## Borrowed ideas

From Anthropic's Rattle, a verified systems language with otherwise little overlap:

- One threat model page with a plain list of known holes.
- Fuzzing and attack-style review instead of read-only review. First targets: the hand-written JSON scanner against `serde_json`, path resolution, archive extraction and adapter parity.
- Honest labelling as a research preview.

## If the project restarts

1. Decide the goal: a learning project, or a bet on adoption.
2. For adoption, try the pivot first: package the operations, grants, previews and result contracts as a library for an existing sandboxed language such as Monty, and look for one agent harness willing to use it.
3. Otherwise remove the blockers, fix the two Lua traps and rerun the ten RC4 workflows before anything else.
