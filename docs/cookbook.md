# Agent cookbook

Run these commands from a checkout after `cargo build --locked --release`. Examples use POSIX shell syntax. A host on Windows can pass the same argument vectors to `target/release/roverlang.exe` and write UTF-8 bytes to stdin. Keep credentials and unrelated files outside granted directories.

## Choose a small interface

```sh
R=target/release/roverlang
"$R" --allow-op=fs.glob api --compact
"$R" api fs.glob --json
"$R" --allow-op=fs.glob --allow-read=examples call fs.glob --json '{"root":"examples","pattern":"**/*.lua"}'
```

The first command returns `fs.glob(pattern, root?)`. The question mark marks an optional argument. Use the second command to learn types and effects. The last call lists Lua files with one read grant. Operation selection alone grants no filesystem access.

## Audit binary duplicates without deleting files

The [audit script](../benchmarks/beta/solutions/duplicates.lua) groups files by content, including zero-byte files. Test it in a fresh directory.

```sh
ROOT=$PWD
D=$(mktemp -d)
mkdir -p "$D/input/uploads/sub"
printf 'one' > "$D/input/uploads/item"
cp "$D/input/uploads/item" "$D/input/uploads/sub/copy"
(
  cd "$D" || exit 1
  printf '%s' '{"max_files":2}' | "$ROOT/target/release/roverlang" \
    --allow-read=input/uploads run "$ROOT/benchmarks/beta/solutions/duplicates.lua" --input-json -
)
```

Expect `{"result":{"groups":[["item","sub/copy"]],"redundant":1},"success":true}`. Set the limit to 1 to exercise refusal. The sample leaves the directory at `$D` for inspection. Use `hash.sha256(path.join({root, relative_path}))` to hash file bytes. A loop variable named `path` would hide the path module.

## Repair a failed workflow

1. Run `target/release/roverlang check benchmarks/beta/solutions/latency.lua --json`. Check the exit status and the success flag. Read `result.warnings` if present. A valid script can still fail on real inputs.
2. Keep the original grants. For [CSV validation](../benchmarks/beta/solutions/latency.lua), use `text:match("^%d+$")` in Lua or `regex.is_match("^[0-9]+$", text)` with the regex module. Percent classes have different meanings in the two APIs.
3. Recheck the expected value and any external effects. For a database mutation, query the batch identifier before retrying an ambiguous response. The [dispatch example](../benchmarks/beta/solutions/dispatch.lua) exercises idempotent replay. For GET retries preserve the original origin and port as in [triage](../benchmarks/beta/solutions/triage.lua).
4. Stage one success with `rover.result(value)`. Use `return` to exit immediately. Return `json.array()` for an empty list. Raise a short error on failure. Avoid including raw inputs in logs.

For file writes, [preview a supported operation](../README.md) with `--dry-run call`. A preview cannot reserve a destination or roll back a workflow. For an executable upgrade keep the prior verified binary available until the replacement passes offline smoke tests. See [distribution rehearsal](rc2.md).

## More complete scripts

| Goal | Example | Important invariant |
| --- | --- | --- |
| Merge planned downtime | [Outages](../benchmarks/beta/solutions/outages.lua) | Convert offsets before comparing timestamps |
| Plan deployments | [Rollout](../benchmarks/beta/solutions/rollout.lua) | Publish completions only at wave boundaries |
| Check storage quotas | [Quotas](../benchmarks/beta/solutions/quotas.lua) | Aggregate before comparing to each limit |
| Verify a distribution | [Release](../benchmarks/beta/solutions/release.lua) | Hash discovered paths and reject unsafe manifest names |
| Review expired backups | [Retention](../benchmarks/beta/solutions/retention.lua) | Preserve the newest copy |
| Reconcile payments | [Reconcile](../benchmarks/beta/solutions/reconcile.lua) | Validate integer amounts before summing |

Run `python3 benchmarks/beta/evaluate.py --rover target/release/roverlang` to exercise all ten references on disposable synthetic inputs. This includes a local HTTP server and a temporary SQLite database.

## Test empty results explicitly

An empty Lua table can represent a map or a list. A plain `{}` encodes as an object when no items match. The same code may pass every nonempty example and still return the wrong JSON type for an empty report. Initialize the list before filtering.

```lua
local candidates = json.array()
for _, name in ipairs(rover.input()) do
    table.insert(candidates, name)
end
table.sort(candidates)
rover.result({candidates=candidates, metadata={}})
```

With input `[]`, require `result.candidates` to equal `[]` and `result.metadata` to equal `{}`. With `["b","a"]`, require `["a","b"]`. The [workflow test](../tests/workflow.rs) checks both envelopes. Keep an empty-case fixture even if preflight succeeds.

## Keep input channels and Lua return values distinct

- If the task names `input/jobs.json`, use `json.read("input/jobs.json")` with a read grant. `rover.input()` returns the caller's separate workflow parameters. An empty parameter object can silently yield zero iterations in `ipairs`. Test with a nonempty file and no parameters.
- Count completed IDs explicitly. The Lua length operator measures a sequence, so `#completed` cannot count string keys like `completed["build"]`. The [deployment planner](../benchmarks/beta/solutions/rollout.lua) checks whether the pending map has any key with `next`.
- Lua can expand all return values of the last expression in a call. `string.gsub` returns the new string and the number of replacements. Assign the string to a local first or use `table.insert(files, (name:gsub(" ", "_")))` to pass one value.
