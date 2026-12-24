#!/bin/bash
# Build a macOS universal (arm64 + x86_64) release binary of docc-table-format.
# Usage: Scripts/build-universal.sh [output-path]
# The default output is .build/universal/docc-table-format.
set -euo pipefail

# Resolve a relative output path against the caller's directory, before the cd.
out="${1:-.build/universal/docc-table-format}"
case "$out" in
  /*) ;;
  *) [ -z "${1:-}" ] || out="$PWD/$out" ;;
esac

if [ -d "$out" ]; then
  echo "error: $out is a directory; give the path of the binary to write" >&2
  exit 1
fi

cd "$(dirname "$0")/.."

swift build -c release --product docc-table-format --arch arm64 --arch x86_64

bin_dir="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
mkdir -p "$(dirname "$out")"
# Replace the file instead of overwriting it: an overwritten, already-run
# binary can be killed by macOS for a stale code signature.
tmp="$(mktemp "$(dirname "$out")/.docc-table-format.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
cp "$bin_dir/docc-table-format" "$tmp"
chmod 755 "$tmp"
mv -f "$tmp" "$out"

lipo -info "$out"
