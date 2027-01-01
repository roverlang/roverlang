# Duplicate attachment audit

Read all regular files recursively under input/uploads including hidden files. There are at most 100 files, ordinary files and directories only. Content can be binary. Group files with the same SHA-256, including empty files. Return {"groups":[["a","dir/b"]],"redundant":1}. Only include groups with more than one file. Use relative names with forward slashes, sorted by UTF-8 bytes within each group. Sort groups by their first name. Redundant is the total number of extra copies beyond one per group.

Workflow input contains max_files, an integer from 0 to 100 inclusive. Reject invalid limits and inventories larger than that limit. An empty directory is valid. Read-only access to input. Do not remove anything.
