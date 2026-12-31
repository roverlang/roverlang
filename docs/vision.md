# Vision

**Roverlang lets a human and an agent automate the same task on a clean machine using one executable.** The binary carries the runtime, common tools, API definitions and examples. A script that needs a third-party program must say so explicitly.

## The first user journey

A developer needs a release inventory on Windows, Linux and macOS. Today an agent might probe for shells, install packages and write separate scripts. With Roverlang the intended workflow is shorter.

1. Read `roverlang guide`. Discover `fs.list` and `json.write` through `roverlang api`.
2. Try a single structured directory listing. Check that the program can read the intended directory.
3. Save a Lua script that lists files, selects artifacts, sorts the inventory and writes JSON. Review the script and grant just the required access.
4. Check and run the same source on each machine. Compare the output, side effects and errors using identical fixtures.

An agent that needs one value can skip script generation. A person who needs to repeat a workflow can keep a readable file in version control.

## Design principles

1. **One executable per target.** Include the interpreter, batteries, help and schemas. Document supported OS versions and system dependencies.
2. **No runtime setup.** A downloaded release works without Cargo, Lua, LuaRocks, Python or a package installation step.
3. **Discoverability.** Every operation has a name, parameter schema, examples, failure modes and required permissions. Agents can fetch only the parts they need.
4. **Readable scripts.** Preserve standard Lua syntax and `.lua` tooling. Prefer obvious names and a small set of consistent conventions.
5. **Portable semantics.** Specify encoding, ordering, paths, process arguments and timeouts. Report unsupported behavior explicitly.
6. **Honest failures.** A missing source, partial copy or failed spawn must never look like successful work.
7. **Structured results.** Keep diagnostics separate from data. A caller should never need to parse a localized error sentence to make a decision.
8. **Controlled side effects.** Check permissions at execution, limit resource use and report what changed. Treat launching external programs as a separate trust decision.
9. **Offline operation.** Keep local tasks and help usable without internet access. Network operations need an explicit grant.
10. **One source of truth.** Generate interfaces and reference material from the same operation definitions. Test every adapter against the same fixtures.

## Scope through 1.0

Prioritize local automation, CI, repeatable release tasks and agent tools. Start with files, paths, data and processes. Add network, archives and databases when their contracts have tests.

Defer a custom parser, a package manager, dynamic native plugins, a second scripting engine and a GUI. Revisit them only when a measured user need justifies their maintenance cost.

The initial platform goal is Windows, Linux and macOS on x86-64 and ARM64. Broader platform claims require execution evidence. [RoverBench](benchmarks.md) defines how we test whether the design actually saves work.
