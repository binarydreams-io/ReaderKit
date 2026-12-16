#!/usr/bin/env bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
workspace="$(mktemp -d "${TMPDIR:-/tmp}/readerkit-minimum.XXXXXX")"
trap 'rm -rf "$workspace"' EXIT HUP INT TERM

# Keep the release lockfile and the consumer's checkout untouched. The package
# declares each external dependency with a single upToNextMajor lower bound.
sed -E 's/\.upToNextMajor\(from: ("[^"]+")\)/exact: \1/g' \
  "$project/Package.swift" > "$workspace/Package.swift"
if ! grep -q '\.package(url:.*exact:' "$workspace/Package.swift" ||
   grep '\.package(' "$workspace/Package.swift" | grep -v 'exact:'; then
  echo 'Could not derive all dependency lower bounds from Package.swift.' >&2
  exit 1
fi

cp -R "$project/Sources" "$project/Tests" "$workspace/"
swift test --package-path "$workspace" -c release -Xswiftc -warnings-as-errors
