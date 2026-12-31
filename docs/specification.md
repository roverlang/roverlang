# Roverlang v0.1 specification

**Draft contract.** The current starter implements `run`, `check`, `--help` and `--version`. Everything else below is proposed for v0.1 unless marked later. The executable is `roverlang` (`roverlang.exe` on Windows). Scripts use standard Lua 5.5 syntax with a curated set of libraries.

## Invocation

| Command after `roverlang` | Behavior |
| --- | --- |
| `run <script.lua>` | Compile text source, then execute it in a fresh state |
| `check <script.lua>` | Compile without running the script. Syntax only. Unknown globals and bad dynamic calls can still fail at runtime |
| `--version` or `-V` | Show the package version |
| `--help` or `-h` | Show supported commands |
| `eval <source>` | Evaluate text under the same policy as `run` |
| `guide` | Print a compact, offline agent guide generated from the registry |
| `api [module or operation] [--json]` | Discover signatures, schemas, examples, errors, effects and grants |
| `<module> <operation> [arguments]` | Call one operation using the terminal adapter |
| `call <module.operation> --json <object>` | Invoke one operation with a JSON argument object. Accept `-` to read it from stdin |

Use exit status 0 for successful execution, 1 for compilation, runtime or operation failure, and 2 for CLI misuse. In human mode, send successful output to stdout and errors to stderr. A successful `check` is silent. Script input files are read by the host. Choosing a script does not grant that script filesystem access.

## First operation

Proposed examples below assume the caller has explicitly granted read access to `./fixtures`. The grant belongs to the invocation, outside the script or JSON payload.

```lua
local text = fs.read("fixtures/notes.txt")
print(text)
```

```sh
roverlang --allow-read=./fixtures fs read fixtures/notes.txt
roverlang --allow-read=./fixtures call fs.read --json '{"path":"fixtures/notes.txt"}'
```

In structured mode, write exactly one UTF-8 JSON object and a newline to stdout. Never mix progress output with the response. Assume a file containing `hello` and one newline.

```json
{"success":true,"result":"hello\n"}
```

For an authorized path that does not exist, exit 1 and return the following shape.

```json
{
  "success": false,
  "error": {
    "code": "FS_NOT_FOUND",
    "operation": "fs.read",
    "message": "File does not exist",
    "path": "fixtures/notes.txt",
    "retryable": false
  }
}
```

Use stable codes for decisions. Messages are for readers. An unauthorized path returns `PERMISSION_DENIED` without exposing whether it exists. In Lua, raise an error catchable with `pcall`. Preserve its code and context. In human CLI mode, show the operation, relevant location and reason.

## Operation catalog

The names in parentheses are also the structured argument keys. Optional arguments appear in brackets. File paths and text are UTF-8. A write that would replace an existing file requires `overwrite=true`.

| Operation | Return or effect | Permission |
| --- | --- | --- |
| `fs.read(path)` | Text preserving line endings and whitespace | Read path |
| `fs.write(path, text[, overwrite])` | Bytes written. Parent directory must exist | Write path |
| `fs.copy(source, destination[, overwrite])` | Bytes copied from a regular file. Reject self-copy | Read source and write destination |
| `fs.exists(path)` | Boolean. Only definite absence returns false | Read path |
| `fs.mkdirs(path)` | True when a directory exists after the call. Idempotent | Write path |
| `fs.list(path)` | Immediate entry names in UTF-8 byte order, including hidden files, excluding dot entries | Read path |
| `fs.stat(path)` | Kind and file size in bytes where applicable. Identify final symlinks | Read path |
| `path.join(parts)` | Join an ordered array of components using platform separators. Reject absolute components after the first | None |
| `path.resolve(path)` | Lexical absolute path relative to invocation directory. No I/O or authorization | None |
| `path.basename(path)` | Final component, empty for root | None |
| `path.extension(path)` | Last extension without the dot, empty for a bare dotfile or no extension | None |
| `json.encode(value)` | Deterministic JSON text | None |
| `json.decode(text)` | Typed value. Keep null, empty arrays and empty objects distinct | None |
| `json.read(path)` | Decode a UTF-8 JSON file | Read path |
| `json.write(path, value[, overwrite])` | Encode and write JSON. Return bytes written | Write path |
| `system.os()` | `windows`, `linux` or `macos` on target platforms | None |
| `system.arch()` | `x86_64` or `arm64` for the running binary | None |
| `system.cwd()` | Absolute invocation directory | Read current directory |
| `env.get(name)` | Value, or null for an unset variable. Preserve empty strings | Named environment read |
| `process.run(program, options)` | Exit status, stdout, stderr and timeout state | Execute approved program with explicit environment and working directory |

## Portability rules

- Resolve relative paths against the invocation directory. Preserve native case sensitivity. Do not silently replace unrepresentable bytes. Check authorization at resource access, including indirect links.
- Validate argument types, required keys and unknown keys before effects. Refuse non-finite numbers, cycles, mixed-key Lua tables and numeric conversions that would silently lose precision. Specify Lua null and array markers before shipping JSON bindings.
- `options.args` is an ordered array of literal arguments. Avoid implicit shells. Use seconds for `timeout`. Keep stdout and stderr separate, drain both to EOF, and report truncation or limits explicitly. Preserve raw text whitespace.
- A child that exits 7 returns `exit_code=7` in a completed process result. A launch failure raises `PROCESS_SPAWN_FAILED`. Record signals and timeouts explicitly. Do not infer success from empty output.
- Grant no host effects by default. Scope reads and writes to roots, environment access to names and process execution to specific programs. No prompts during machine calls. A script cannot widen its grants.

## Before freezing the contract

Specify JSON markers, numeric bounds, size limits, timeout defaults, signal representation, grant flag grammar and platform-specific exceptions with fixtures. Add stable source locations to diagnostics where available. Advanced static validation and MCP transport are later milestones. A check cannot predict arbitrary side effects.
