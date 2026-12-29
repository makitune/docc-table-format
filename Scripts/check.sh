#!/bin/bash
# The checks to run before handing work back: build, test, lint, and the plugin tests when `Package.swift` or the
# plugins differ from `main`. Stops at the first failure and exits 1. Prints the formatted `wide-spans` table last, to be read.
set -u

cd "$(dirname "$0")/.." || exit 1
log="$(mktemp)" || exit 1
trap 'rm -f "$log" "$log.short"' EXIT

# fail <stage>: prints the error lines and the end of the log, and exits.
# Color codes are removed and long lines cut, as a failed build logs command lines of thousands of characters.
fail() {
    echo "FAIL $1"
    sed $'s/\e\\[[0-9;]*m//g' "$log" | cut -c 1-300 >"$log.short"
    grep -E '^error:|:[0-9]+:[0-9]+: (error|warning):|[Ff]atal error|recorded an issue|^FAIL' "$log.short" | head -n 40
    echo ...
    tail -n 20 "$log.short"
    exit 1
}

# run <command...>
run() {
    "$@" >"$log" 2>&1 || fail "$*"
    echo "ok   $*"
}

run swift build
run swift test
run swift format lint -r -s Package.swift Plugins Sources Tests

# Compared with where the branch left `main`, including uncommitted and untracked files.
# If git cannot tell, the plugin tests run.
plugins=(Package.swift Plugins Scripts/test-plugins.sh)
if ! base="$(git merge-base main HEAD)" || ! git diff --quiet "$base" -- "${plugins[@]}" ||
    [ -n "$(git ls-files --others --exclude-standard -- "${plugins[@]}")" ]; then
    run Scripts/test-plugins.sh
fi

sample=Tests/DocCTableFormatTests/Fixtures/format/wide-spans/input.md
formatted="$(swift run docc-table-format format "$sample" 2>"$log")" || fail "format $sample"
printf -- '--- format %s\n%s\n' "$sample" "$formatted"
