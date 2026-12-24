#!/bin/bash
# Build a macOS universal (arm64 + x86_64) release binary of docc-table-format.
# Usage: Scripts/build-universal.sh [output-path]
# The default output is .build/universal/docc-table-format.
set -euo pipefail

cd "$(dirname "$0")/.."

out="${1:-.build/universal/docc-table-format}"

swift build -c release --product docc-table-format --arch arm64 --arch x86_64

bin_dir="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
mkdir -p "$(dirname "$out")"
cp "$bin_dir/docc-table-format" "$out"

lipo -info "$out"
