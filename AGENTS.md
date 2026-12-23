# Throne Kill Switch

Start with [the generated source map](docs/CONTEXT.md). Read the relevant
functions before changing behavior. The English and Russian READMEs describe
the same operator workflow. Keep them in sync.

## Architecture and invariants

- The macOS LaunchDaemon runs a root-owned copy of the Perl CLI. A checkout
  and an installed service have independent configurations. Editing files in
  Git does not deploy changes.
- Startup installs a minimal PF block before discovery. Runtime changes replace
  only the dedicated anchor in one transaction. Preserve other PF consumers,
  verify the reference PID and token, and retain the final outbound block.
  Never introduce a default global state flush or disable PF globally.
- A routing event is a hint. Authorize only a unique active utun tied to the
  expected root ThroneCore process and kernel socket. Ambiguity removes the
  tunnel exception. Preserve the PID check, periodic reconciliation and
  fallback polling. The daemon must not depend on a working network.
- Keep server address groups separate by protocol and port. Treat configuration
  as data. Early blocking, trial rollback and emergency disable must work
  without a valid user configuration when needed for recovery.
- The watcher releases its lock while waiting. Disable must prevent it from
  recreating the anchor. A normal stop of the watcher alone leaves blocking on.
- Changes to PF, launchd, system files and network connectivity affect the
  operator's Mac. Use the unprivileged tests by default. Keep live trials
  separate and retain a recovery path. Never publish real endpoints or logs.

## Development

Run `sh scripts/check.sh` on macOS. For an interactive login session also run
`sh test-cli.sh --launchd`. Read [CONTRIBUTING.md](CONTRIBUTING.md) for hook
setup. Edit this file when design decisions change. The generator updates
the map from code, but cannot infer new architectural intent.
