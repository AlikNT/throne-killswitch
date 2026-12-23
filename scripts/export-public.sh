#!/bin/sh
# Export an explicit list of source files. Never copy the working directory.
set -eu
if [ "$#" -ne 1 ]; then
    echo 'Usage: sh scripts/export-public.sh NEW_DIRECTORY' >&2
    exit 1
fi
case "$1" in
    /*) out=$1 ;;
    *) out=$PWD/$1 ;;
esac
cd "$(dirname "$0")/.."
perl scripts/context.pl --check
if [ -e "$out" ] || [ -L "$out" ] || [ -e "$out.zip" ] || [ -L "$out.zip" ]; then
    echo 'Choose a new directory and archive name.' >&2
    exit 1
fi
umask 022
mkdir "$out"
mkdir -p "$out/.githooks" "$out/.github/workflows" "$out/docs" "$out/scripts"
for file in .gitignore .githooks/pre-commit .githooks/pre-merge-commit \
    .github/workflows/check.yml AGENTS.md CONTRIBUTING.md LICENSE README.md \
    README.ru.md SECURITY.md docs/CONTEXT.md local.throne-killswitch.plist \
    scripts/check.sh scripts/context.pl scripts/export-public.sh \
    scripts/setup-hooks.sh scripts/test-context.sh servers.example.conf \
    service.sh test-cli.sh test.sh throne-ks; do
    test -f "$file" && test ! -L "$file" || { echo "Invalid input: $file" >&2; exit 1; }
    cat "$file" > "$out/$file"
    if [ -x "$file" ]; then chmod 755 "$out/$file"; fi
done
cd "$(dirname "$out")"
zip -q -X -r "$out.zip" "./$(basename "$out")"
unzip -tq "$out.zip"
echo "Exported $out and $out.zip"
