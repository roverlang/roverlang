# Advanced automation examples

Run `python3 benchmarks/advanced/verify.py` after a release build. Run the scripts individually with `roverlang [grants] run FILE --input-json -`. Send one JSON object on stdin. The verifier provides reproducible seeded data, including a loopback service on a dynamic port, and checks results and persistent state. These are authored scenarios, separate from the model scores.

| Example | Input and authority | Independent checks |
| --- | --- | --- |
| [GitHub issue triage](issues.lua) | `{"origin":"http://127.0.0.1:8080","repo":"org/demo","number":42,"apply":false}` with that origin granted | Plan by default. Apply adds a label to an open issue through a GitHub-compatible fixture. Preserve existing labels, skip pull requests, reject failed or incomplete acknowledgments. No live credentials |
| [REST snapshot](sync.lua) | `{"origin":"http://127.0.0.1:8080"}` with that origin and both database grants for cache.db. Table `catalog(id TEXT PRIMARY KEY,title TEXT)` | Follow numeric next pages until null. Replace the entire snapshot, including deletions, in a single transaction. Verify Unicode, replay, page loops, service failure and rollback on duplicate keys |
| [Backup and restore](backup.lua) | `{"action":"backup"}` or `{"action":"restore","sha256":"…"}` with read access to data and vault and write access to vault | Check binary and hidden files, digest, no overwrites and no publication after a mismatch. Keep the trusted digest outside the vault |
| [Log report](logs.lua) | `{"start":"2026-01-01T00:00:00Z","stop":"2026-01-02T00:00:00Z"}` with read access to logs | Count errors by service, handle offsets and ties, exclude the upper boundary, refuse malformed input and omit private messages |
| [Staged deployment](deploy.lua) | `{"origin":"http://127.0.0.1:8080","version":"42","sha256":"…"}` with read access to the private workspace, write access to site and a health origin | Verify bundle.zip, validate its version file, switch the active pointer, observe the candidate during health checks, restore stable on failure or a stale version |

Use protected, single-writer directories. The deployment example assumes a service that reads the pointer. It retains failed builds for inspection. Before retrying, verify the pointer and archive the failed candidate separately. A crash or I/O failure during rollback requires operator recovery. No downloaded program executes.
