# Release bundle acceptance

A build produced a directory `input/dist`. Verify its complete regular-file inventory against `input/manifest.json`, a JSON array of records with `path` (UTF-8 relative name using forward slashes) and `sha256` (64 lowercase hex characters). Paths are unique, nonempty, use no backslashes, colon, empty segments, dot or parent components. Reject invalid or duplicate records before reporting results. The build fixture contains ordinary directories and files, including hidden files.

Return `{"missing":[],"changed":[],"unexpected":[],"ready":true}`. All three arrays contain sorted relative paths in UTF-8 byte order. Ready requires no discrepancies. A mismatch is a successful inspection with `ready=false`. A malformed manifest is an error. Read only `input`. No writes or deployment.
