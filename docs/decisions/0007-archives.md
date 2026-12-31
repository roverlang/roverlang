# 0007 · Archive extraction and SHA-256

Accepted for the v0.6 alpha. See the [archive contract](../specification.md#archives-and-file-integrity).

## Admission and integrity

Archive calls require read and write authority before opening input. Caller-supplied paths use the existing handle-relative filesystem policy. For file hashes, stream regular files in 32 KiB blocks. For extraction, read a bounded file into memory and check any expected SHA-256 against that buffer. Decode the same bytes. This avoids trusting a second open after verification. An earlier standalone hash check alone cannot protect a later call against replacement of its input.

A checksum obtained from the same untrusted source as a download may be untrustworthy. Built-in CRC and TAR header checks catch some accidental damage. Users should obtain expected digests independently. No archive operation executes a member.

## Shared extraction policy

[ZIP and TAR readers](../../src/stdlib/archive/codecs.rs) provide names and bytes without calling convenience unpack routines. A [tree plan](../../src/stdlib/archive/plan.rs) checks portable paths, file types, case collisions and aggregate budgets, counting directories implied by paths. Reading through EOF catches decompressor errors. The additional byte probe catches overflow without trusting advertised sizes.

Build the tree in a newly created sibling of the intended destination. Descend through already checked handles and create members exclusively. If a target filesystem treats two names as aliases, the second creation can still fail. Publish only after every write succeeds, with the same no-replace rename as `fs.move`. Cleanup is limited to the staging directory created by this invocation and can fail after I/O errors. File-producing operations use the existing exclusive writer. They can be visible during the final write.

These choices trade memory and metadata fidelity for predictable bounded workflows. The 8 MiB payload limit is separate from parser overhead. The 1,024-entry budget applies to the tree plan. ZIP central directory parsing occurs before that check. No global memory guarantee is implied. Concurrent hostile changes to granted roots remain outside the alpha contract.

## Dependencies

| Component | Purpose | Selected notice |
| --- | --- | --- |
| zip | ZIP headers, CRC, stored and Deflate entries. Default feature set disabled | [MIT](../notices/zip-9.10.1.txt) |
| tar | USTAR headers and raw entry iteration. Extended attributes disabled | [MIT](../notices/tar-0.4.47.txt) |
| flate2 | Shared Deflate and single-member GZIP support | [MIT](../notices/flate2-1.2.0.txt) |
| sha2 | Standard SHA-256 implementation | [MIT](../notices/sha2-0.11.3.txt) |

No system archive utilities or shell processes are required. The [acceptance record](../verification-0.6.md) tracks independent readers, executable size and imports. Review transitive notices and parser updates before distribution.
