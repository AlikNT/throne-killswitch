# Contributing

Use a macOS checkout with Git and the system Perl. Review scripts before
running them. Development and CI tests run without administrator privileges.

## Keep the context current

[AGENTS.md](AGENTS.md) records the project's design and safety invariants.
[docs/CONTEXT.md](docs/CONTEXT.md) is a generated map of the CLI, service,
tests, source links and settings. Update the design notes yourself when
changing the architecture. Keep both READMEs consistent with the CLI.

Review the files under `.githooks/` and `scripts/`, then enable hooks once
per clone. Git does not automatically enable repository hooks.

```sh
sh scripts/setup-hooks.sh
```

The installer sets the local Git option `core.hooksPath` to `.githooks`.
It refuses to override another hook directory or existing executable hooks.
To undo this setup run `git config --local --unset core.hooksPath` if that
setting still points to this project's hooks.

On ordinary commits and automatic merge commits, the hook reads source
files **from the Git index** and stages just the generated map. Stage changes
to the implementation and tests before committing. Keep hand-written notes
outside the generated file. Fast-forward pulls receive the version already
committed upstream. The hook does not run on each editor save. To refresh
the map from working files or verify it without changes, use

```sh
perl scripts/context.pl
perl scripts/context.pl --check
```

After a manual refresh, stage `docs/CONTEXT.md` together with the source
changes. The hook stops if this file has unstaged edits. The input list is
defined in `scripts/context.pl`. Extend it when adding runtime components.
The hook also rejects common private filenames, including a forced addition
of `servers.conf`. Review staged contents yourself for credentials and real
endpoints, including those in examples, screenshots and commit messages.

## Tests

```sh
sh scripts/check.sh
```

The suite checks the source map, hook behavior in a temporary repository,
configuration parsing, PF syntax, CLI, watcher, diagnostics and trial rollback.
It uses a mock for changes to PF. The GitHub workflow runs the same command.
An interactive macOS login also supports `sh test-cli.sh --launchd` for
a temporary user job. `sh test-cli.sh --benchmark` counts external command
invocations over 22 seconds with a mock tunnel and the real routing socket.

In a pull request, describe the change, tested versions, commands run and
remaining gaps. Never attach raw packet captures, complete state tables,
private server configurations or tokens.

## Prepare a public snapshot

Run `sh scripts/export-public.sh ../throne-killswitch-public` with a fresh
destination. It exports an explicit list of working files and creates a ZIP
without Git metadata or private configuration. Update the list when adding
files. Review the exported content and run `sh scripts/check.sh` there.
If you start a new repository from the export, configure the public Git
author identity you want before the first commit. Include hidden files
such as `.github` and `.githooks`. To enable local hooks, run the setup
script after `git init`.
