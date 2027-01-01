# Third-party distribution review · RC1

Engineering review on 2027-01-01. The six private builds from 96763f4 matched the locked normal and build graphs for the corresponding targets. Both CPU variants had 157 packages on Linux, 158 on macOS and 159 on Windows. The union contains 166 package versions. The original archives omitted nested texts and Rust library attribution. Supersede them for distribution review. Keep all rehearsal builds private.

## Scope and disposition

- Checked registry archive SHA-256 values against Cargo.lock. Compared the ordinary license files against the archived originals. The [review index](notice-review.json) records declared license expressions and SHA-256 for 331 files, including extracted notices. Ship upstream texts verbatim, including alternative grants and copyright notices. Retain the Roverlang BSD-3-Clause license separately.
- The [policy](../deny.toml) checks registry sources and an allowed license choice with cargo-deny 0.22.3. Preserve Apache licenses and upstream NOTICE files, BSD and MIT attribution and disclaimers, Unicode data terms, ISC, Zlib, LLVM exceptions and CDLA terms. No project license replaces an upstream grant. Reassess terms for modifications or source redistribution.
- Include AWS-LC and Fiat texts and Jitter Entropy attribution, SQLite's dedication, the Unicode license under regex-syntax and Lua's upstream header. mlua-sys uses the matching mlua project's text. Include LuaJIT copyright for build inventory completeness. The interpreter is Lua. Inventory includes build tools even when their code is absent from the binary.
- Include the building toolchain's Rust library copyright report, license texts and verbose version separately. System libraries supplied by the OS are outside this inventory. Reassess any redistributed runtime libraries or installers before adding them.

## Repeat the check

Run `cargo deny --locked --exclude-dev check licenses sources`, install rust-docs for the selected compiler, then run [rehearsal](rehearsal.md) on each native target. The target digest is SHA-256 of sorted unique `name-version` lines joined with LF without a trailing newline. Review the normal and build edges of `cargo tree --locked --target TRIPLE --edges normal,build --prefix none --format '{p}'` against the ZIP inventory. The packager rejects unreviewed inputs and rereads the archived texts against the checkout's approved hashes.

For updates, inspect added and removed packages, license choices, bundled sources, source headers, exceptions and compiler changes before changing either JSON file. Record any new extraction rule in scripts/notices.py. Have another reviewer compare the diff to checksum-verified upstream archives. A filename scan cannot identify every embedded attribution. This assessment covers the current binary ZIP format and supplies engineering evidence for distribution review. It does not provide legal clearance.
