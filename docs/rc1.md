# Roverlang 1.0.0-rc.1

This candidate is for private evaluation. Use the [quick start](../README.md), [API snapshot](api-v1.json), [agent guide](../examples/guide.lua) and [security policy](../SECURITY.md). After unpacking a verified archive, use the executable at its root instead of the source checkout's target/release path.

## Test a narrow policy

From the unpacked directory on a POSIX host, request one operation and grant read access to the examples directory.

```sh
./roverlang --version
./roverlang --allow-op=fs.read --allow-read=examples --audit call fs.read --json '{"path":"examples/hello.lua"}'
./roverlang --allow-op=fs.read --allow-read=examples --audit mcp
```

The first call returns script text as JSON and writes a metadata event to stderr. The MCP server reads newline-delimited protocol messages until stdin closes. On Windows use the packaged roverlang.exe. Start a separate process for each policy.

## Migration from 0.13.0

Without an explicit operation list the existing catalog remains available. When using the list, include all registered operations the script needs, including conversions. Lua language functions, `json.array`, `json.null` and workflow input and result helpers remain available independently. A registered function may implement several effects. For example, permitting `json.write` with a write grant can write a file even if `fs.write` is absent. Operation selection never replaces resource authorization.

For read-oriented clients, switch from `--allow-net` to `--allow-net-read`. Remove any unrestricted grant for that origin. Supply the entire origin with its actual port. Staging `rover.result` does not terminate a script.

Under `--audit`, consume error codes and retry metadata. Paths, fields, source hints and free-form error messages are withheld in machine failures. Successful data, protocol IDs and ordinary output can still contain secrets. Protect them separately.

## Promotion criteria

Keep the v1 snapshot fixed during qualification. A breaking change requires an explicit migration review. The previous [model trial](verification-0.10-0.13.md) left Luna first-attempt completion below target. Replaying accepted scripts on this candidate does not remeasure generation. Before stable distribution, confirm the audience, dedicated security contact, supported OS and library minimums, final notice review and production signing and verification process. The [package rehearsal](rehearsal.md) uses disposable keys. No production trust root or distribution approval is implied.
