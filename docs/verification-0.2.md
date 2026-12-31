# Filesystem acceptance record

The target is development build `0.2.0-alpha.1`. The scope is the [v0.2 filesystem contract](specification.md#filesystem-trees). Existing v0.1 tests remain in the suite.

| Requirement | Evidence |
| --- | --- |
| Recursive inventory | [Tree fixtures](../tests/tree.rs) assert exact sorted paths including nested entries, Unicode, dotfiles and a sibling whose name shares a directory prefix |
| Glob filters | Root and nested matches, one-character Unicode matching, case sensitivity, empty sets, invalid patterns and traversal attempts |
| Temporary files and directories | Distinct real entries under a granted root, rejection outside the grant and failure for missing parents |
| Moves | File and directory renames, each missing grant, missing sources, existing destinations, and unchanged contents on refusal |
| Deletion | Missing source, root protection, independent delete grant, refusal of implicit recursion and successful explicit cleanup |
| Link and limit handling | A link cycle and an escaping link are excluded from traversal. Recursive deletion refuses a linked tree or one deeper than 64 levels before removing any fixture. Windows uses directory junctions |
| Adapter parity | [Catalog tests](../tests/catalog.rs) exercise 26 operations through Lua, CLI and JSON. Temporary names are compared by parent and entry type rather than expected random bytes |
| Release behavior | [Standalone verifier](../scripts/standalone.py) runs [tree.lua](../examples/tree.lua) with an empty PATH in a temporary directory, checks its output and confirms the previous directory inventory is restored |

## Clean checkout

On Apple Silicon, an independent local clone passed formatting, Clippy with warnings denied, all 19 integration tests, the release build and the standalone verifier. All shell examples in the [README](../README.md) were run from that clone. No system Lua installation is required.

## Cross-platform results

[CI run 52881057444](https://github.com/roverlang/roverlang/actions/runs/52881057444) verified implementation commit `07c92b7`. All three runners passed formatting, Clippy, 19 integration tests, the release hello script and the standalone examples. The startup sample is the median of 25 warm empty-script launches on each runner. These timings are smoke measurements only.

| Target | Executable bytes | Median startup |
| --- | ---: | ---: |
| macOS ARM64 | 1,512,112 | 3.172 ms |
| Linux x86-64 | 1,727,344 | 2.838 ms |
| Windows x86-64 | 1,928,192 | 9.725 ms |

Imports showed native platform libraries only, with no external Lua or Windows Visual C++ redistributable DLL. Other CPU and OS combinations, adversarial concurrent mutations and rollback after partial removal are outside this verification. No release was published.
