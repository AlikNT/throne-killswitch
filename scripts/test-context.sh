#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
# Tests must never commit to the caller's repository.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
mkdir -p "$dir/docs" "$dir/scripts"
cp -R .githooks "$dir/"
cp scripts/context.pl scripts/setup-hooks.sh "$dir/scripts/"
cp throne-ks service.sh local.throne-killswitch.plist servers.example.conf test*.sh .gitignore "$dir/"
cd "$dir"
git init -q
git config --local user.name 'Hook Test'
git config --local user.email 'test@example.invalid'
git config --local commit.gpgsign false
git config --local core.hooksPath .githooks
sh scripts/setup-hooks.sh
git add .
git commit -qm initial
perl scripts/context.pl --check
printf '\nsub staged_example { }\n' >> throne-ks
git add throne-ks
printf '\nsub unstaged_example { }\n' >> throne-ks
if perl scripts/context.pl --check 2>/dev/null; then exit 1; fi
git commit -qm partial
git show HEAD:docs/CONTEXT.md | grep -q staged_example
if git show HEAD:docs/CONTEXT.md | grep -q unstaged_example; then exit 1; fi
grep -q unstaged_example throne-ks
git restore throne-ks
perl scripts/context.pl --check
echo private > servers.conf
git add -f servers.conf
if git commit -qm private 2>/dev/null; then exit 1; fi
echo 'Context hook OK'
