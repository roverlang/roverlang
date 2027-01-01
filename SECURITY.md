# Security policy

## Reporting privately

For this private candidate, contact the repository administrator (GitHub @urban233) directly through the private channel used to arrange access. If you have no direct contact, ask the person who invited you to arrange a confidential introduction. Send only the version, platform, impact and a minimal example using synthetic data. Omit credentials, production URLs, database contents and raw audit logs. Do not put sensitive details into repository issues, discussions or public channels.

The repository administrator owns private triage. Target an acknowledgement within two business days. For suspected signing compromise or exposure of sensitive data, suspend distribution immediately and escalate privately to the owner. Reproduce with synthetic inputs, coordinate a fix, test the affected targets, and tell the reporter the disposition before closing. Confirm a dedicated externally reachable reporting channel and on-call coverage before external distribution. The current review covers the 1.0.0-rc.2 candidate. Pre-release builds have no long-term support commitment.

## Deployment boundaries

- Run reviewed scripts and trusted clients. Use a separate OS identity or isolated worker for untrusted jobs. Keep the executable, scripts, database and working directory protected from unrelated writers.
- Start a fresh process for each client and trust boundary. Pass an exact operation list and the smallest resource grants. Omission of the list exposes the entire catalog, while host resources still require grants.
- Read access combined with network or process access can transfer data. GET and HEAD permit query strings and headers. The host must enforce destination policy separately when required.
- An approved child runs with the operating system user's authority. Never grant a shell, interpreter or general command runner to a client that should have narrower rights.
- Use audit mode when logs or error transcripts leave the job boundary. Keep successful output private. Audit events do not prove that a remote side effect was committed. Reconcile state before retrying.

Read [the operating guide](docs/hardening.md) and [release notes](docs/rc1.md) for limitations and verification. Use only builds acquired through a trusted channel. Rehearsal signatures have no publisher identity.
