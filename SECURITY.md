# Security policy

## Reporting privately

For the public repository, use GitHub’s [Report a vulnerability](https://github.com/roverlang/roverlang/security/advisories/new) form when enabled. The report goes to maintainers privately. During private evaluation, contact the repository administrator (GitHub @urban233) through the channel used to arrange access. If the form is unavailable, ask the person who invited you for a confidential introduction.

Do not disclose details in issues, pull requests, discussions or public logs. Include the version and platform, impact and a minimal example with synthetic data. Omit credentials, production URLs, database contents and raw audit logs.

The repository administrator owns triage and aims to acknowledge reports within two business days. We will assess the impact, reproduce with synthetic data, coordinate remediation and disclosure with the reporter, and verify affected targets. Suspected signing compromise or exposure of sensitive data calls for an immediate distribution hold.

## Supported versions

The current release candidate is 1.0.0-rc.4. We investigate reports against the latest candidate. Earlier pre-releases have no long-term support commitment. There is no production signing identity yet.

## Deployment boundaries

- Run reviewed scripts and trusted clients. Use a separate OS identity or isolated worker for untrusted jobs. Keep the executable, scripts, database and working directory protected from unrelated writers.
- Start a fresh process for each client and trust boundary. Pass an exact operation list and the smallest resource grants. Omission of the list exposes the entire catalog, while host resources still require grants.
- Read access combined with network or process access can transfer data. GET and HEAD permit query strings and headers. The host must enforce destination policy separately when required.
- An approved child runs with the operating system user's authority. Never grant a shell, interpreter or general command runner to a client that should have narrower rights.
- Use audit mode when logs or error transcripts leave the job boundary. Keep successful output private. Audit events do not prove that a remote side effect was committed. Reconcile state before retrying.

Read [the operating guide](docs/hardening.md) and [release notes](docs/rc3.md) for limitations and verification. Use only builds acquired through a trusted channel. Rehearsal signatures have no publisher identity.
