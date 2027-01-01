# Independent review handoff

**Awaiting a separate reviewer.** The [maintainer assessment](security-review.md), automated checks and [notice review](third-party-review.md) are evidence for the reviewer. Independent approval requires an assessment by someone separate from the implementation. Keep the review and evidence private.

## Scope

Record the exact checkout, workflow ID and six ZIP digests. RC1 runtime baseline is 96763f4. The revised package baseline is ebf20a8. Include later signing changes in the scope before activating a key. Verify the patch range and lockfile, and record any exclusions. Review the [trust assumptions](../SECURITY.md) for trusted scripts and per-client workers with host-enforced isolation.

| Question | Evidence to reproduce |
| --- | --- |
| Do launch grants remain distinct from operation selection across adapters? | tests/security.rs, tests/mcp.rs, tests/http.rs, tests/process.rs, tests/sqlite.rs, tests/tree.rs and packaged MCP replay |
| Are denials free of effects and are sensitive failures redacted? | Run scripts/hardening.py, scripts/regressions.py and scripts/resilience.py with synthetic data. Compare stdout, stderr and filesystem state |
| Are packages traceable and attributable? | Rebuild per AGENTS.md. Compare inventories to locked target graphs and archived texts to upstream. Check nested and embedded notices and compiler licenses |
| Can the publisher be authenticated independently? | Inspect CI permissions and artifact selection. Review signing.md, run the disposable tests and witness the hardware and recovery checks before activation |

Run in a disposable environment. Use the private channel in SECURITY.md for sensitive results. Acknowledge residual host isolation, subprocess, egress, native dependency and key loss risks explicitly. A passing scan does not address these by itself.

## Required return record

Provide reviewer identity, independence statement, date, revision, targets, checks actually run, exclusions, evidence references, findings by severity, recommended remediation and disposition. Require a named owner for accepted residual risks. Block promotion for unresolved high-impact findings or incomplete evidence. Retest corrections, record the resulting commit and obtain an explicit signed or authenticated decision. Reopen review for material changes.
