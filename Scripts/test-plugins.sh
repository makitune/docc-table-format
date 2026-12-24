#!/bin/bash
# Runs the SwiftPM plugins on a scratch package that depends on this one, and checks what they do.
# It needs the same dependencies as `swift build` (the network or the cache), and takes about half a minute.
# The path of this repository must not contain `"` or `\`.
set -u

root="$(cd "$(dirname "$0")/.." && pwd -P)" || exit 1
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
failures=0

pkg="$work/consumer"
mkdir -p "$pkg/Sources/App" "$pkg/docs" || exit 1
cat >"$pkg/Package.swift" <<PACKAGE
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "App",
    dependencies: [.package(path: "$root")],
    targets: [.executableTarget(name: "App")]
)
PACKAGE
echo 'print(1)' >"$pkg/Sources/App/main.swift"
printf '| a   | b   |\n| --- | --- |\n| 1   | 2   |\n' >"$pkg/docs/good.md"
printf '| a | b |\n|-|-|\n| 1 | 2 |\n' >"$pkg/docs/messy.md"

# expect <name> <exit code> <text the output must contain, or empty; "!text" if it must not> <command...>
expect() {
    local name="$1" code="$2" text="$3" output status
    shift 3
    # Not in the package, so that the plugin has to find its folder; and no input, in case SwiftPM asks.
    output="$(cd "$work" && "$@" 2>&1 </dev/null)"
    status=$?
    if [ "$status" -ne "$code" ]; then
        echo "FAIL $name: exit $status, expected $code"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    elif [ "${text#!}" != "$text" ] && grep -qF -- "${text#!}" <<<"$output"; then
        echo "FAIL $name: the output has '${text#!}'"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    elif [ -n "$text" ] && [ "${text#!}" = "$text" ] && ! grep -qF -- "$text" <<<"$output"; then
        echo "FAIL $name: the output lacks '$text'"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    else
        echo "ok   $name"
    fi
}

swift_package() { swift package --package-path "$pkg" "$@"; }

expect "check finds the messy file" 1 "docs/messy.md" swift_package docc-table-check
expect "check does not repeat the finding" 1 "!exited with" swift_package docc-table-check
expect "check passes without it" 0 "" swift_package docc-table-check --exclude docs/messy.md
expect "check needs no write permission" 0 "" swift_package docc-table-check docs/good.md
expect "check takes a file" 1 "docs/messy.md" swift_package docc-table-check docs/messy.md
expect "a missing option value reaches the tool" 1 "Missing value" swift_package docc-table-check --exclude
expect "a usage error is reported with its code" 1 "exited with 64" swift_package docc-table-check --exclude
expect "a path after -- is a path" 0 "" swift_package docc-table-check -- docs/good.md
expect "format asks for the permission" 1 "allow-writing-to-package-directory" swift_package docc-table-format
expect "format rewrites" 0 "" swift_package --allow-writing-to-package-directory docc-table-format
expect "check passes after format" 0 "" swift_package docc-table-check
echo '{"style": "tight"}' >"$pkg/.docc-table-format.json"
expect "the settings file of the package is used" 1 "docs/good.md" swift_package docc-table-check
echo '{}' >"$work/other.json"
expect "--config wins over the settings file" 0 "" swift_package docc-table-check --config "$work/other.json"

if [ "$failures" -ne 0 ]; then
    echo "$failures failed."
    exit 1
fi
echo "All passed."
