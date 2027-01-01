# Public source launch

This checklist covers source visibility. A public source tree does not imply a binary release. Do not tag 1.0, enroll a key or distribute rehearsal binaries as signed releases.

## Before changing visibility

- Obtain the owner's explicit publication decision. Confirm that the default branch contains the prepared RC3 tree, including SECURITY.md, the PR workflow and contributor guidance. Preserve the existing history and author attribution. Check all remote references again for new material.
- Recheck [visibility consequences](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/managing-repository-settings/setting-repository-visibility). Existing workflow history, logs and retained artifacts require separate review. Check artifact expiry and visibility immediately before launch. Wait for any unapproved files to expire or obtain express approval for removal. Keep historical links marked as evidence of earlier revisions.
- Scan the complete history and revised files locally with Gitleaks. Inspect findings manually. Check logs and nested ZIPs separately. No scanner guarantees the absence of sensitive material.
- Verify that the token defaults to read access, Actions cannot approve PRs and no secrets, privileged environments or self-hosted runners are available to untrusted contributions. Review inherited organization settings too.
- Verify that the rollback SHA in ci.yml resolves to the intended RC2 predecessor. Run actionlint, the [local checks](../../AGENTS.md) and the [launch smoke test](../../scripts/launch_smoke.py) on a clean build.

## Immediately after public visibility is authorized and active

Use repository settings with an administrator. The commands below show the intended GitHub settings. Read existing rules first. A protection PUT replaces existing configuration. Reconcile any newer or stricter controls before applying changes. Neither the workflow nor the smoke test changes these settings.

1. Enable [private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository). Verify the report form from a non-maintainer account without submitting a report. Confirm the contact and response target in SECURITY.md.
2. Require maintainer approval for every outside collaborator's fork workflow. Keep the token read-only and PR approvals by Actions disabled. Inspect workflow changes and any scripts they invoke before approving a run.
3. Protect main using the [proposed policy](main-protection.json). It requires a pull request, resolved conversations, an up-to-date branch and the GitHub Actions check named Verify candidate. Admins are included. Zero mandatory reviewers allows the sole maintainer to merge their own passing PR. Require independent approval when there is a second maintainer. Keep force pushes and deletion disabled.
4. Enable secret scanning and push protection where available. Confirm that the private reporting form, issue templates, README and contribution links work for visitors before announcing the project.

```sh
# Apply only after confirming the public repository and reviewing live settings.
repo=roverlang/roverlang
test "$(gh api "repos/$repo" --jq .visibility)" = public || exit 1
gh api --method PUT "repos/$repo/private-vulnerability-reporting"
gh api --method PUT "repos/$repo/actions/permissions/fork-pr-contributor-approval" -f approval_policy=all_external_contributors
gh api --method PUT "repos/$repo/branches/main/protection" --input .github/launch/main-protection.json
```

Read all three endpoints back with GET. Match the check provider to GitHub Actions app 15368. Confirm the PR requirement with a harmless test branch. If a check fails, repair it through review instead of disabling protections.

## Qualification

The public CI workflow uses standard hosted runners, a read-only token, pinned action commits and no production credentials. The six target jobs and two policy checks feed Verify candidate. Private repositories run these jobs only through manual dispatch. The first public run requires explicit authorization. Validate the public PR path, including a failure, cancellation and a fork approval. Keep the six-target CI results separate from the [local candidate record](../../reviews/candidates/README.md).

No PR or push uploads test packages. Manual dispatch on upstream main has an optional share_test_archives input. It publishes rehearsal files as workflow artifacts for one day and verifies the combined six-package set. This exposes the files to readers of the repository. Use it only with explicit approval for those exact files. Even a successful rehearsal requires separate stable release approval.
