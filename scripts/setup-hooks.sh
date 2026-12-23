#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
git rev-parse --show-toplevel >/dev/null
old=$(git config --get core.hooksPath || true)
if [ -n "$old" ] && [ "$old" != .githooks ]; then
    echo "Existing core.hooksPath: $old. Integrate .githooks/pre-commit manually." >&2
    exit 1
fi
if [ -z "$old" ]; then
    for hook in "$(git rev-parse --git-path hooks)"/*; do
        case "$hook" in *.sample) continue ;; esac
        if [ -f "$hook" ] && [ -x "$hook" ]; then
            echo "Existing hook: $hook. Integrate .githooks/pre-commit manually." >&2
            exit 1
        fi
    done
fi
git config --local core.hooksPath .githooks
echo 'Enabled repository hooks in .githooks'
