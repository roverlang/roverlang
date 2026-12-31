# 0004 · Supervise process execution and separate live output

Accepted for the v0.3 alpha.

## Contract

Agents need a single parseable completion response. A long-running program may also need to show progress before exit. Keep `process.run` synchronous and make progress opt-in with `stream=true`. Each pipe reader emits one JSON line per decoded chunk on Roverlang stderr. A lock covers the entire record. Preserve the final captured strings and the existing status fields for all three adapters. Clients that enable events must drain both host pipes concurrently.

A bounded buffer per stream holds the final result. An incomplete UTF-8 suffix stays in that buffer until another read completes the character. Continue draining after a failure so a full pipe cannot prevent the child from finishing. A consumer may already have seen progress when a later read fails. Only the final response confirms complete capture.

## Lifetime and platform choice

Use `command-group` 5.0.1 to start a Unix process group or a Windows Job Object. On Windows the library starts the process suspended, assigns it to the job and then resumes it. This closes the window for spawning children before assignment. Observe the leader's status separately so a descendant cannot delay the timeout check. Terminate the group on expiry and request cleanup of remaining members when the leader exits. Allow two seconds for pipe EOF.

The caller trusts the executable. Unix programs can change groups and an executable can use its own OS permissions. Job assignment can fail under restrictive Windows policies. Keep the existing explicit executable grant and never fall back to an unsupervised launch. This operation is unsuitable for launching persistent services.

## Dependencies

`command-group` (MIT or Apache-2.0) brings in `nix` (MIT) on Unix and `winapi` (MIT or Apache-2.0) on Windows. These are build dependencies of the executable and require no additional end-user installation. Retain the MIT notices for [command-group](../notices/command-group-5.0.1.txt), [nix](../notices/nix-0.27.1.txt) and [winapi](../notices/winapi-0.3.9.txt) with distribution notices. Track native imports and release size in the [acceptance record](../verification-0.3.md).
