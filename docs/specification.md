# Roverlang 1.0.0-rc.4 specification

**Candidate v1 contract.** This describes the common runtime, filesystem operations, process automation, HTTP, data processing, archives, SQLite and MCP over stdio. See the [frozen v1 compatibility policy](compatibility.md). The executable is `roverlang` (`roverlang.exe` on Windows). Scripts use standard Lua 5.5 syntax with a curated set of libraries.

## Invocation

| Command after `roverlang` | Behavior |
| --- | --- |
| `run <script.lua> [--json or --input-json INPUT] [-- args...]` | Execute a fresh Lua state with optional [workflow data](specification.md#workflow-data) |
| `check <script.lua> [--json]` | Compile without running the script. Check syntax and common direct calls against the embedded libraries and registry |
| `--version` or `-V` | Show the package version |
| `--help` or `-h` | Show supported commands |
| `eval <source>` | Evaluate text under the same policy as `run` |
| `mcp` | Serve the local tools interface over stdin and stdout until EOF |
| `guide` | Print a compact, offline agent guide generated from the registry |
| `api [module or operation] [--json or --compact]` | Discover signatures, schemas, examples, errors, effects and grants |
| `<module> <operation> [arguments]` | Call one operation using the terminal adapter |
| `call <module.operation> --json <object>` | Invoke one operation with a JSON argument object. Accept `-` to read it from stdin |

Use exit status 0 for successful execution, 1 for compilation, runtime or operation failure, and 2 for CLI misuse. In human mode, send successful output to stdout and errors to stderr. A successful `check` is silent. Script input files are read by the host. Choosing a script does not grant that script filesystem access.

## Workflow data

`arg[0]` holds the script name. Arguments after `--` populate `arg[1]` onward exactly as supplied, even when they resemble host flags. Ordinary runs send `print` to stdout.

`--input-json` accepts one JSON value or `-` for bounded UTF-8 stdin. `--json` supplies JSON null. These options enable `rover.input()` and `rover.result(value)`. Input is a Lua value shared within the run. Call `rover.result` once with a portable value, using `json.null` for null. The host snapshots the value immediately and emits the success envelope only after normal completion. Missing results return `MISSING_RESULT`. An unhandled Lua error discards the result. Completed host effects remain in place. In this mode `print` goes to stderr, or is suppressed with `--audit`. Protect stdout and ordinary script diagnostics as sensitive.

See [API compatibility](compatibility.md) for field diagnostics, JSON budgets and retry rules. A failed response write returns status 1 when delivering a successful result. No second write to the same failed output is attempted.

## Dry runs

Place `--dry-run` before `call NAME --json INPUT`. Only `fs.write`, `json.write`, `fs.copy` and `fs.move` support this mode. The normal typed handler checks grants, names, source availability, destination parents, link policy and overwrite conflicts. Copy reads the bounded source. Success returns a preview envelope.

```json
{"success":true,"result":{"dry_run":true,"operation":"fs.write","effects":"write file"}}
```

A preview creates no staging files and never renames or writes. It cannot reserve a path, predict free space, verify OS write access or guarantee that a cross-volume move will succeed. Recheck the real outcome. Other registered operations return `PREVIEW_UNSUPPORTED`. Combining this flag with a script, direct command or MCP server returns usage status 2. Use `check` for a non-executing preflight.

Use `api --compact` to print one signature per line with a trailing `?` for optional parameters. The module or operation filter and operation allowlist apply in every discovery format. Use `--json` for the complete descriptor.

A successful `check FILE --json` returns `result.valid=true` and may include `result.warnings` with up to 16 entries in source order. Each has a code, one-based line and suggestion. `MODULE_SHADOW` identifies a binding that may hide a preloaded module. `LUA_PATTERN_IN_REGEX` flags a percent class in the literal first argument of a direct regex call. Literal percents and intentional bindings are legal. Text and audit modes omit these advisories. A fatal check error takes precedence.

After compilation, UTF-8 scripts receive a best-effort lexical check for unknown globals, missing functions and positional argument counts. Errors include `UNKNOWN_GLOBAL`, `UNKNOWN_OPERATION` or `ARGUMENT_COUNT`, a one-based `line` and a `suggestion`. Lua syntax and runtime errors include hints when a line is available. Machine mode remains a single envelope. The preflight limit is 200,000 tokens. Dynamic tables, aliases, indirect calls and multiple returns may evade checks. A local binding can suppress checks elsewhere in the chunk. Custom global environments can yield false positives. Execution still uses Lua directly and enforces grants independently.

## Audit events

Place `--audit` before the command to emit one JSON line on stderr per completed registry invocation. The host chooses this mode. Each record contains only registry metadata, a preview flag and a stable status.

```json
{"event":"operation","operation":"fs.write","effects":"write file","dry_run":true,"status":"OK"}
```

With audit enabled, structured CLI errors and MCP tool failures retain a stable code and retry flag. Caller-supplied paths, arbitrary operation names, diagnostic text, hints and field details are suppressed. Successful output and MCP request IDs are still data. Lua code can inspect protected call errors internally.

Status describes the handler outcome. A successful child invocation can return a nonzero child exit code. The effect description comes from the operation definition. It does not confirm publication. Non-machine failures also emit a `failure` event containing only a status. Argument decoding never includes the rejected value in a schema mismatch message. Audit mode rejects child `stream: true` before launch. The Lua `warn` global is disabled. See [audit limitations](hardening.md#audit-coverage) for data outside this log.

## Operation selection

The host can repeat `--allow-op=NAME` before a command. Invalid names and wildcard patterns fail at startup. CLI, JSON and Lua dispatch still require the appropriate resource grants and return `PERMISSION_DENIED` for operations outside the selection. API listings and the guide catalog reflect the selected names. Examples illustrate the complete runtime. The preflight checker validates names against the runtime independent of execution policy. MCP discovery and lookup use the same selected catalog. A hidden tool receives the ordinary unknown-tool response. This selection is fixed for the session.

## MCP over stdio

Start `roverlang [grants] mcp` with a separate process for each trust boundary. The session inherits the working directory and fixed command-line grants. No request can add a grant. Discovery shows all operations, including those that need more access. Review grants before launching, especially executable access. Any client connected to the process can exercise its full authority.

Send one UTF-8 JSON-RPC 2.0 object per line. Use distinct string or signed 64-bit integer request IDs. Read each response by ID. Notifications omit the ID. Stdout carries only protocol data. The server supports tools and ping. Batches, script evaluation, prompts, resources and network transports are outside this interface.

1. Send `initialize` with `protocolVersion`, `capabilities` and `clientInfo` containing `name` and `version`. The server selects `2025-06-18` when requested and offers `2025-11-25` otherwise. Disconnect if the selected version is unsupported.
2. Send `notifications/initialized`. Request `tools/list` without a cursor. The single page contains all tools, registry input schemas and output envelopes. The `_meta` keys `roverlang/permissions`, `roverlang/effects`, `roverlang/errors` and `roverlang/example` describe each operation.
3. Send `tools/call` with `name` and optional object `arguments`. Missing arguments default to `{}`. The server ignores `_meta` for policy decisions.

```json
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"time.format","arguments":{"milliseconds":0}}}
```

Read `result.structuredContent` for `{"success":true,"result":"1970-01-01T00:00:00Z"}`. Text content contains the same serialized envelope. A tool failure returns `isError: true` with `success: false` and an `error` object containing the operation, code, message, retryability and optional path. Check these fields before retrying. A denied operation leaves the session open.

Malformed JSON returns `-32700`, invalid requests including oversized records `-32600`, unknown methods `-32601` and invalid protocol parameters or unknown tools `-32602`. Tool requests before readiness return `-32002`. Each input record including its newline is limited to 16 MiB. At most 16 calls totaling 16 MiB of input may be outstanding. Excess calls return `-32000`. Tool execution is serial. Continue draining replies while sending requests.

Send `notifications/cancelled` with `params.requestId` set to the original ID. If cancellation arrives before completion, the server suppresses the reply and skips queued work. Running operations stop cooperatively. Process execution stops the managed process group, SQLite checks during execution and before commit, and selected file operations check before publication. Blocking I/O may wait until timeout. Cancellation cannot reverse existing effects. Inspect state before repeating a mutation. Closing stdin allows 250 ms for pending calls to finish before signalling cancellation and waiting for worker cleanup.

## First operation

The examples below assume the caller has explicitly granted read access to `./fixtures`. The grant belongs to the invocation, outside the script or JSON payload.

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
| `fs.list(path)` | Up to 100,000 immediate entry names in UTF-8 byte order, including hidden files, excluding dot entries | Read path |
| `fs.stat(path)` | Kind and file size in bytes where applicable. Identify final symlinks | Read path |
| `fs.walk(path)` | Sorted relative names of regular files and directories below the root | Read root |
| `fs.glob(pattern[, root])` | Sorted relative paths of matching regular files. Root defaults to `.` | Read root |
| `fs.temp_file(path)` | Create an empty file in an existing directory and return its path | Write directory |
| `fs.temp_dir(path)` | Create a unique subdirectory and return its path | Write directory |
| `fs.move(source, destination)` | Rename a file or directory to a vacant path and return true | Read and delete source, write destination |
| `fs.remove(path[, recursive])` | Delete a regular file or empty directory and return true. Set recursive to true for a tree | Delete path |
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
| `http.request(url[, options])` | Object with `status`, `headers` and UTF-8 `body` | Connect to origin |
| `http.download(url, path[, options, overwrite])` | Number of bytes saved from a successful GET | Connect to origin and write path |
| `csv.decode(text)` | Array of rows of strings | None |
| `csv.encode(rows)` | CSV with LF record endings | None |
| `yaml.decode(text)` | One portable document | None |
| `yaml.encode(value)` | Flow-style YAML | None |
| `toml.decode(text)` | Object representing the document | None |
| `toml.encode(value)` | TOML from a null-free object | None |
| `regex.is_match(pattern, text)` | Boolean indicating a match anywhere | None |
| `regex.find_all(pattern, text)` | Array of full matches in order | None |
| `regex.replace(pattern, text, replacement)` | Text with all matches replaced literally | None |
| `encoding.encode(text, format)` | Base64 or hexadecimal text | None |
| `encoding.decode(text, format)` | UTF-8 string | None |
| `time.parse(text)` | Signed Unix milliseconds | None |
| `time.format(milliseconds)` | UTC timestamp | None |
| `time.now()` | Current Unix milliseconds | Wall clock, no grant required |
| `hash.sha256(path)` | Lowercase SHA-256 hexadecimal digest | Read file |
| `hash.verify(path, sha256)` | True on match, error otherwise | Read file |
| `zip.create(source, destination)` | ZIP byte count | Read directory and write file |
| `zip.extract(source, destination[, sha256])` | Sum of expanded file sizes | Read file and write directory |
| `tar.create(source, destination)` | TAR byte count | Read directory and write file |
| `tar.extract(source, destination[, sha256])` | Sum of expanded file sizes | Read file and write directory |
| `gzip.compress(source, destination)` | GZIP byte count | Read file and write file |
| `gzip.decompress(source, destination[, sha256])` | Expanded byte count | Read file and write file |
| `sqlite.query(path, sql[, params])` | Array of row objects | Read database |
| `sqlite.execute(path, sql[, params])` | Commit one mutation and return its change count | Read and write database |
| `sqlite.transaction(path, statements)` | Commit a batch and return ordered change counts | Read and write database |

## Portability rules

- Resolve relative paths against the invocation directory. Preserve native case sensitivity. Do not silently replace unrepresentable bytes. Check authorization at resource access, including indirect links.
- Validate argument types, required keys and unknown keys before effects. Refuse non-finite numbers, cycles, mixed-key Lua tables and numeric conversions that would silently lose precision. Use the Lua markers below.
- `options.args` is an ordered array of literal arguments. Avoid implicit shells. Use seconds for `timeout`. Keep stdout and stderr separate, drain both to EOF, and report truncation or limits explicitly. Preserve raw text whitespace.
- A child that exits 7 returns `exit_code=7` in a completed process result. A launch failure raises `PROCESS_SPAWN_FAILED`. Record signals and timeouts explicitly. Do not infer success from empty output.
- Grant no host effects by default. Scope reads and writes to roots, environment access to names and process execution to specific programs. No prompts during machine calls. A script cannot widen its grants.

## Grant grammar and adapter conventions

Grants precede the command and may repeat. Values are literal, with no wildcard expansion by Roverlang. Relative file names start at the invocation directory, including names used by an external script. Network origins use the URL normalization rules below.

| Grant | Boundary |
| --- | --- |
| `--allow-read=DIR` | Read files and inspect entries in an existing root. Use `.` for the working directory |
| `--allow-write=DIR` | Create or replace files and make subdirectories under an existing root. Does not grant read |
| `--allow-delete=DIR` | Remove or move entries beneath this directory. Independent of read and write |
| `--allow-db-read=FILE` | Query one existing SQLite file |
| `--allow-db-write=FILE` | With a read grant for that file, create or modify the database and manage its rollback journal |
| `--allow-op=NAME` | Select an exact registered name. Repeat for multiple names. Omit for the full registry. This grants no resource access |
| `--allow-net-read=ORIGIN` | Restrict an HTTP(S) origin to GET and HEAD. A broader grant for the same origin permits other supported methods |
| `--allow-net=ORIGIN` | Connect to an HTTP or HTTPS origin, for example `https://api.example.org`. All paths and supported methods are included |
| `--allow-env=NAME` | Read exactly this name. Missing values become JSON null and Lua `json.null` |
| `--allow-exec=FILE` | Launch an existing trusted executable by path. No PATH search. Use an explicit `.exe` on Windows |

Pass direct CLI arguments in the listed order. Strings are literal. Use JSON syntax for arrays, objects, booleans and generic JSON values. Direct string results are emitted without an added newline. Use `call` when the result type matters. The structured stdin limit is 16 MiB. A complete JSON input, including a CLI payload or MCP envelope, may contain up to 200,000 values. Each array, object and scalar counts once. Object keys do not count as values. Excess input returns `LIMIT_EXCEEDED` or MCP `-32600` before dispatch. `api --json` returns an array, and a single named operation returns one descriptor. `check FILE --json` returns a success envelope with `{"valid":true}` or an error. Human-mode script errors stay on stderr.

A script can handle errors with `local ok, result = pcall(fs.read, path)`. On failure, inspect `result.code`, `result.operation`, `result.message` and the optional `result.path`. Inspect the descriptor's `errors` for operation-specific codes. Malformed JSON uses `INVALID_JSON` and bad argument types use `INVALID_ARGUMENT`.

## Filesystem trees

- `walk` and `glob` omit the root itself, include dotfiles, skip links and special files, and sort complete UTF-8 paths by byte order. Results always use `/`. Use `path.join({root, name})` to access a result. A link supplied as a path beneath a grant is refused.
- Patterns are relative, case-sensitive and limited to 1024 bytes. Use `*` within one component, `?` for one character, character classes such as `[ab]`, and `**` as a whole component for recursive matching. No backslashes, empty components, `.` or `..`. An empty match returns an empty array. A missing root fails.
- Traversal stops with `LIMIT_EXCEEDED` beyond 64 levels or 100,000 collected entries. Globbing filters after traversal. No partial result is returned. Non-UTF-8 names raise `INVALID_UTF8`.
- Temporary entries use a random suffix and exclusive creation inside a caller-selected existing directory. Paths preserve the supplied parent and use the native join convention. The caller owns cleanup. Choose a private root for sensitive data.
- A move uses one same-filesystem rename. Existing destinations return `FS_EXISTS`. A missing source returns `FS_NOT_FOUND`. No implicit parent creation, merging or copy-and-delete fallback occurs.
- Moving or deleting a grant root itself is refused. Final links and special files are refused as sources. Recursive removal checks the whole tree first and refuses links, including Windows junctions. Removal proceeds from children to parents. Concurrent changes or I/O errors can still leave a partially removed tree. Use trusted, quiescent directories.

## Data and resource limits

- JSON integers must fit signed 64 bits. Decimal and exponent forms use finite binary64. Object keys sort deterministically. In Lua, use `json.null` to preserve null, `json.array()` for an empty array, and `{}` for an empty object. Dense 1-based tables are arrays. Mixed keys, sparse lists, cycles and more than 64 table levels fail.
- File reads, JSON reads and binary copies accept at most 8 MiB. Empty files and trailing whitespace survive unchanged. Overwrites stage a new file beside the old file, so existing permissions and hard links need not carry over. A new copy never overwrites by default.
- Beneath a granted root, parent traversal components and link traversal are refused. `stat` and `exists` inspect a final link itself. A caller selecting a root must trust that root. Lexical `path.resolve` does no I/O but can reveal the invocation directory. Grants do not hide path strings from a script.

## Script budgets

| Resource | Bound and scope |
| --- | --- |
| Source | 8 MiB including comments for `run`, `eval` and `check`. Probe one extra byte before compiling a file |
| Lua allocator | 64 MiB per VM including compilation. Lua may collect garbage or raise a memory error |
| VM execution | 10,000 hook ticks at intervals of 1,000 instructions, approximately ten million instructions. Short coroutines and native calls affect accounting |
| Time | 60 seconds from VM setup, checked cooperatively. Process and HTTP timeouts are shortened to the remaining budget |
| Operation callbacks | 10,000 attempts per script including argument failures |
| Arguments | Each Lua callback allows 200,000 expanded values and 16 MiB of string and key bytes in aggregate. Shared subtrees count on each visit |
| Output | 8 MiB across `print` calls including tab separators and LF. Reject a line before writing if it exceeds the remaining budget |

Instruction, output and callback exhaustion latch a failure even across a protected call. A conversion failure applies to that call. Script-wide limits do not apply to a persistent MCP session. The VM heap limit excludes Rust allocations, external libraries and child processes. See the [residual risks](hardening.md) for deployment assumptions.

## Process execution

`process.run(program, options)` requires an exact `--allow-exec=PATH` grant. Windows requires an explicit `.exe`. Roverlang invokes the executable directly with the invocation directory as its working directory and stdin closed. Grant only trusted programs outside writable roots. They run with the user's OS rights.

| Option | Default | Meaning |
| --- | --- | --- |
| `args` | No arguments | Literal strings, including spaces and empty strings. No shell expansion. Windows programs with custom command-line parsers can interpret quoting differently |
| `env` | Empty map | Clear inherited variables and pass only supplied string pairs. Use `env.get` with a named grant to copy a host value. Avoid keys differing only in case on Windows |
| `timeout` | 30 | Whole seconds from 1 through 3600 |
| `stream` | `false` | Emit live JSON lines on Roverlang stderr and retain final capture |

Empty environment names, names containing `=` and NUL in names, values or arguments fail with `INVALID_ARGUMENT`. Each stream has a separate 1 MiB UTF-8 limit. Excess output produces `LIMIT_EXCEEDED` and malformed text produces `INVALID_UTF8`. The final result contains `exit_code`, `signal` (Unix), `timed_out`, `stdout` and `stderr`. Unavailable status fields are null. Check `timed_out` before interpreting platform-specific exit codes.

A live event looks like this.

```json
{"event":"process.output","stream":"stdout","text":"ready\n"}
```

`stream` identifies child `stdout` or `stderr`. Concatenate text per stream in arrival order. Chunk boundaries and ordering between streams vary. Consumers must read both host pipes concurrently. Events can reveal sensitive child output and may precede an error. Machine stdout still carries one final response.

On timeout Roverlang terminates the Unix process group or Windows job and waits for the leader. On ordinary exit it requests cleanup of remaining members. A Unix descendant can leave the group. Inherited pipes still open two seconds after leader exit cause `PROCESS_IO`. See the [supervision decision](decisions/0004-process.md).

Use only trusted scripts. Apply OS-level isolation and resource limits where strict containment is required.

## HTTP and downloads

Give the caller a scheme, hostname or IP address and optional port. Omit paths, queries, credentials and fragments from grants. The default ports are 80 for HTTP and 443 for HTTPS. Host normalization includes case folding and international domain names. Subdomains need separate grants. Grant only trusted names and addresses. A hostname grant follows DNS, including resolutions to private addresses. No ambient proxies, stored cookies or custom CA files are used. HTTPS verifies the certificate and hostname against bundled WebPKI roots.

Both operations accept an optional options object.

| Key | Default | Contract |
| --- | --- | --- |
| `method` | `GET` | `GET`, `HEAD`, `POST`, `PUT`, `PATCH` or `DELETE`. Downloads require `GET` |
| `headers` | Empty map | String pairs. No case-insensitive duplicates, host override, framing, connection, proxy or encoding controls |
| `body` | Absent | UTF-8 string up to 8 MiB for POST, PUT, PATCH or DELETE |
| `timeout` | 30 | Whole seconds from 1 to 300, shared across redirects |
| `max_bytes` | 8388608 | Response payload limit from 1 to 8388608 bytes, including chunked responses |

For example, the following Lua function sends JSON to an approved endpoint. The caller supplies the URL. The function checks for a successful REST creation before decoding the body.

```lua
local function create(url, item)
    local reply = http.request(url, {
        method = "POST",
        headers = {["Content-Type"] = "application/json"},
        body = json.encode(item)
    })
    assert(reply.status == 201, "creation failed")
    return json.decode(reply.body)
end
```

`http.request` returns HTTP error statuses as data. Header names are lowercase and each value is an array of strings, preserving repeated fields. HEAD returns an empty body. Invalid UTF-8 produces `INVALID_UTF8`. There is no automatic decompression. GET and HEAD follow up to five same-origin redirects for 301, 302, 303, 307 and 308. Other methods return the redirect response. A different scheme, host or effective port fails with `PERMISSION_DENIED` even if separately granted.

`http.download` verifies write authority before making the request. It accepts 2xx responses except 206 and responses with Content-Range. Other statuses raise `HTTP_STATUS`. It buffers the complete bounded response before writing. Parents must exist. Creation is exclusive unless `overwrite=true` requests staged replacement. A truncated fixed-length or chunked transfer leaves existing files untouched. An EOF-delimited message alone cannot prove completeness. See the [example](../examples/http.lua) for a byte-count check.

Invalid options fail with `INVALID_ARGUMENT`. Oversized bodies or headers (32 KiB header budget) produce `LIMIT_EXCEEDED`. Invalid or excessive redirects raise `HTTP_REDIRECT`. Deadlines raise `HTTP_TIMEOUT`. Connection, TLS verification and transfer failures use `HTTP_IO` without including request URLs or headers. A failed transfer can still have changed server state. Avoid blindly retrying writes.

## Data formats and time

The [data example](../examples/data.lua) composes all six modules. Decoders take text directly. For a file, use an explicit read grant and compose operations such as `csv.decode(fs.read("report.csv"))`. For an empty list in Lua, use `json.array()`.

### CSV

A row is a nonempty array of strings. All rows have the same number of columns. A header is an ordinary row. Whitespace, leading zeroes, Unicode and embedded line endings are preserved. An empty document decodes to zero rows. A blank record has one empty field. A final record terminator adds no extra row.

Use comma delimiters, LF or CRLF record endings and double quotes. Inside a quoted field, double a literal quote. Encoding quotes empty fields and fields containing commas, line breaks or double quotes. It ends each record with LF. Ragged rows, misplaced quotes and bare CR outside quotes raise `INVALID_CSV`. A field of the wrong type raises `INVALID_ARGUMENT`.

### YAML and TOML

These operations preserve portable data. They discard comments, formatting and original key order. Objects have string keys, integers fit signed 64 bits and floats must be finite.

- YAML accepts one block or flow document. Quoted and block scalars stay strings. Plain decimal integers, unsigned `0x` and `0o` integers, decimal floats, booleans and nulls are typed. Quote identifiers such as `"001"`. Mapping keys must resolve to strings. Duplicate keys, malformed syntax and extra documents raise `INVALID_YAML`. Anchors, aliases, explicit tags and non-string keys are unsupported. Output uses compact JSON flow syntax accepted by YAML 1.2.
- TOML requires an object at the root. Tables and arrays of tables are supported. Native dates, times and nonfinite numbers have no portable counterpart. Use quoted timestamps for `time.parse`. Nulls cannot be encoded. Syntax errors, duplicate keys and out-of-range TOML integer literals raise `INVALID_TOML`.
- Unsupported values raise `UNREPRESENTABLE`. Encoders read back the generated document and compare values before returning it.

### Matching and encoding

Regex uses the Rust regex syntax with Unicode enabled. Use inline flags such as `(?i)` for case-insensitive searches. Matches do not overlap. Zero-width matches advance on character boundaries. Replacement is literal, including dollar signs. Invalid patterns, backreferences in patterns and lookaround raise `INVALID_REGEX`.

Use `base64` for the standard alphabet with required padding where applicable or `hex` for lowercase output and either case on input. Encoders consume UTF-8 text. Decoders reject malformed input, whitespace, invalid padding and noncanonical trailing bits with `INVALID_ENCODING`. Valid encoded bytes that cannot form UTF-8 raise `INVALID_UTF8`. Unknown formats raise `INVALID_ARGUMENT`.

### Time

`time.parse` accepts RFC 3339 with `T` or `t`, an explicit offset or Z and at most three fractional digits. `time.format` normalizes to UTC with Z and drops insignificant fractional zeroes. The representable UTC years are 0000 through 9999. Invalid dates, missing offsets, leap seconds, finer precision and out-of-range instants raise `INVALID_TIME`. `time.now` uses the system wall clock and may move backwards. It is unsuitable for measuring elapsed time.

### Limits

CSV text, YAML and TOML documents, regex input and replacement output, and both sides of encoding conversions have an 8 MiB limit. CSV permits 100,000 fields. YAML and TOML permit 100,000 value nodes and depth 64 below the root. Regex patterns are limited to 4,096 bytes with a 2 MiB compiled size setting and 100,000 matches per collection or replacement. Exceeding these budgets raises `LIMIT_EXCEEDED`. Transport and parser limits also apply.

## Archives and file integrity

Hashing streams regular files through a read grant with constant scratch space. It can handle files larger than the archive budget. Verification accepts exactly 64 hexadecimal digits in either case. Bad syntax raises `INVALID_ARGUMENT` and a different digest raises `CHECKSUM_MISMATCH`. A digest only establishes integrity relative to the supplied expectation. Get that expectation through a trusted channel.

The optional `sha256` argument to extraction or decompression checks the complete input file before parsing. It covers the archive bytes, including compression. Omit it for an unchecked digest. Format validation still applies. For CLI calls, pass the digest as literal text. For example, an agent can use this payload with `call zip.extract --json` and the required grants.

```json
{"source":"bundle.zip","destination":"unpacked"}
```

### Formats

- ZIP and TAR creation take the contents of a directory, including empty directories and hidden files. Names use `/` and are sorted by UTF-8 bytes. The source directory itself is omitted. Links and special files are refused. Extraction writes only ordinary files and directories. Original permissions, owners and timestamps are not restored.
- ZIP supports stored and Deflate entries. Duplicate names, overlapping entries and inconsistent headers are refused. Encrypted entries are unsupported. Reading through EOF checks the file CRC.
- TAR creation uses USTAR. Names must fit its name and prefix fields. Extraction accepts basic regular file and directory records with two terminating zero blocks. It rejects links, extended metadata records, sparse entries and appended archives. TAR header checksums do not cover the payload.
- GZIP processes one member. The destination name comes from the caller. Concatenated members, trailing bytes and invalid checksums are refused. For `.tar.gz`, decompress to a new TAR file and then extract that file. See [archive.lua](../examples/archive.lua).

### Limits and failure behavior

Both the archive file and total expanded file contents are limited to 8 MiB each. ZIP and TAR allow up to 1,024 entries including implicit directories. Each path is limited to 32 components and 1,024 UTF-8 bytes. Host file systems and USTAR may impose tighter limits.

Reject absolute paths, empty components, `.`, `..`, backslashes, drive prefixes, control characters, Windows-reserved punctuation and device names, and components ending in a dot or space. Refuse duplicates, lowercase name collisions and paths requiring a file to act as a directory. Unsafe entries raise `UNSAFE_ENTRY`, corrupt or unsupported formats raise `INVALID_ARCHIVE` and budget violations raise `LIMIT_EXCEEDED`.

All destinations must be new and their parent directories must exist. A pre-existing destination produces a filesystem error. Extraction validates the full tree before staging beneath the granted parent. A no-replace rename publishes the completed tree. File outputs use exclusive creation after conversion. Cleanup on filesystem failure is best effort. Use trusted, quiescent roots. The runtime cannot guarantee cleanup after a crash.

## SQLite persistence

SQLite is bundled. Each call opens a separate connection to one local database. Use an existing, trusted private parent directory and reserve the database and its journal filenames for SQLite. A database grant names an exact path. General filesystem grants do not authorize SQL. Database grants do not authorize raw file operations. A caller with raw file access can still read or change database bytes outside SQLite, so keep unrelated grants separate.

- `sqlite.query` needs `--allow-db-read=FILE`. Missing databases return `DB_NOT_FOUND`. The connection is read-only. Rows are objects with unique column names. Use aliases for duplicate names and `ORDER BY` when order matters. Zero rows return an empty array.
- `sqlite.execute` and `sqlite.transaction` need both database grants. They may create the file. A failed first write can leave an empty file. Existing non-database contents are refused. Each mutation accepts a single non-row-returning statement. Use queries separately. Counts include foreign-key cascades. Ordinary table creation returns zero.
- `sqlite.transaction` takes an array of 1–128 objects, each containing `sql` and optional `params`. Statements run in order under one immediate transaction. Any statement or commit failure rolls back the batch. No partial counts are returned.

For example, the following transaction creates a table and inserts a row. It returns `[0,1]` on a new database.

```json
{"path":"tasks.db","statements":[{"sql":"CREATE TABLE tasks(id INTEGER PRIMARY KEY, name TEXT UNIQUE)"},{"sql":"INSERT INTO tasks(name) VALUES (?)","params":["test"]}]}
```

### Values and parameters

Bind values through an ordered list using anonymous `?` placeholders. Supply exactly one value for each placeholder. Named and numbered slots are rejected. Parameters cannot stand for identifiers. Select table and column names from trusted application code. SQL strings containing a NUL are invalid, while bound text can contain NUL.

Parameters accept strings, signed integers, finite numbers, booleans and null. Use `json.null` in Lua. SQLite stores booleans as 0 and 1 and can apply column affinity. Results preserve SQL NULL, integer, finite real and UTF-8 text. For BLOBs use `hex(column)`. Raw BLOBs, invalid UTF-8 and nonfinite numbers raise `UNREPRESENTABLE`. Duplicate result keys and wrong parameter counts raise `INVALID_ARGUMENT`.

### Policy and budgets

Use rollback-journal databases. WAL, URI filenames, `:memory:`, parent traversal, final database links and linked journal files are unsupported. The runtime controls transaction boundaries. SQL cannot attach databases, manage savepoints, run PRAGMAs, load extensions, create temporary objects or access virtual tables. Use supported table and index operations, ordinary queries and data mutations. Foreign keys are enabled. Double quotes denote identifiers.

The SQL budget per statement is 64 KiB, 256 parameters and 128 semicolon characters including those in literals or comments. SQLite limits columns to 128 and individual values and encoded rows to 8 MiB. Queries stop above 10,000 rows or 8 MiB of compact JSON result data. A progress handler interrupts operations after approximately ten million virtual machine instructions across the call. Lock waiting is bounded to two seconds. These limits do not bound database file growth or total wall time.

Denied access returns `PERMISSION_DENIED`. Malformed or unsupported SQL generally returns `DB_SQL`. Other codes include `DB_CONSTRAINT`, `DB_BUSY`, `DB_FORMAT`, `DB_IO` and `LIMIT_EXCEEDED`. Database diagnostics omit raw SQL and bound parameter values. Use structured stdin for sensitive inputs to avoid passing them on a command line.
