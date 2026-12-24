#!/bin/bash
# Runs the SwiftPM plugins on a scratch package that depends on this one, and checks what they do.
# It needs the same dependencies as `swift build`, and takes about a minute the first time.
set -u

root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

pkg="$work/consumer"
mkdir -p "$pkg/Sources/App" "$pkg/docs"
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

# expect <name> <exit code> <text the output must contain, or empty> <command...>
expect() {
    local name="$1" code="$2" text="$3" output status
    shift 3
    output="$(cd "$pkg" && "$@" 2>&1)"
    status=$?
    if [ "$status" -ne "$code" ]; then
        echo "FAIL $name: exit $status, expected $code"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    elif [ -n "$text" ] && ! grep -qF -- "$text" <<<"$output"; then
        echo "FAIL $name: the output lacks '$text'"
        echo "$output" | sed 's/^/    /'
        failures=$((failures + 1))
    else
        echo "ok   $name"
    fi
}

swift_package() { swift package --package-path "$pkg" "$@"; }

expect "check finds the messy file" 1 "docs/messy.md" swift_package docc-table-check
expect "check passes without it" 0 "" swift_package docc-table-check --exclude docs/messy.md
expect "check needs no write permission" 0 "" swift_package docc-table-check docs/good.md
expect "check takes a file" 1 "docs/messy.md" swift_package docc-table-check docs/messy.md
expect "a missing option value reaches the tool" 1 "Missing value" swift_package docc-table-check --exclude
expect "format asks for the permission" 1 "allow-writing-to-package-directory" swift_package docc-table-format
expect "format rewrites" 0 "" swift_package --allow-writing-to-package-directory docc-table-format
expect "check passes after format" 0 "" swift_package docc-table-check
echo '{"style": "tight"}' >"$pkg/.docc-table-format.json"
expect "the settings file of the package is used" 1 "docs/good.md" swift_package docc-table-check

if [ "$failures" -ne 0 ]; then
    echo "$failures failed."
    exit 1
fi
echo "All passed."
