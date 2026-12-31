# 0003 · Filesystem operations

**v0.2 decision.** Use the same typed operation registry for the [six new functions](../specification.md#filesystem-trees). Avoid implicit OS temporary roots, implicit deletion rights and shell expansion.

## Reading trees

Use directory handles from the invocation context. The scanner opens each child without following links. It builds a bounded inventory and sorts complete UTF-8 paths, using a slash on all systems. This fixes ordering even when a sibling file name sorts between a directory and its descendants. A glob filters the inventory in memory. The matcher cannot open a path or broaden a grant. A narrow pattern still pays for the full scan.

## Changes to names and contents

- Temporary entries are ordinary persistent files or directories under an authorized parent. A UUID provides randomness. Exclusive creation determines whether the operation succeeds.
- A separate delete grant protects existing workflows that only received write access. Removal of nonempty trees requires an explicit recursive argument. Preflight checks for unsupported entries and traversal limits before any deletion. Reverse path order visits descendants first. Concurrent writers can invalidate the inventory and the operation has no rollback.
- A move checks source read and delete authority and destination write authority. Use a single no-replacement system call. Linux and macOS pass checked directory handles to `renameat_with`. Windows derives the two parent paths from live directory handles and passes their leaf names to `MoveFileExW` with zero flags. The Windows call resolves names again, so the parent directories must be trusted and stable. Cross-volume moves fail instead of falling back to copy and deletion.
- Link traversal is refused. When moving a whole directory the OS renames the entry without walking its contents. No isolation against hostile filesystem mutations, mounts or privileged processes is claimed.

## Dependencies

`glob` provides matching only. `uuid` supplies v4 names. Target-specific `rustix` and `windows-sys` expose native rename behavior. All four offer MIT and Apache-2.0 licensing options per Cargo metadata. Retain the project BSD-3-Clause license and collect dependency notices before distribution.
