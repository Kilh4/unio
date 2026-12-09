#!/usr/bin/env bash
# Runs `swift test` for every local package (or the ones given as arguments).
# Packages without a Tests folder are only built. Works on macOS and Linux.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# -gt 0 ]]; then
  packages=("$@")
else
  packages=()
  # (a while-read loop instead of mapfile: macOS still ships bash 3.2)
  while IFS= read -r dir; do packages+=("$dir"); done \
    < <(find Packages -name Package.swift -not -path '*/.build/*' -exec dirname {} \; | sort)
fi

failed=()
for pkg in "${packages[@]}"; do
  echo "▶ $pkg"
  if [[ -d "$pkg/Tests" ]]; then cmd=test; else cmd=build; fi
  if ! swift "$cmd" --package-path "$pkg"; then failed+=("$pkg"); fi
done

if [[ ${#failed[@]} -gt 0 ]]; then
  printf '✘ failed: %s\n' "${failed[@]}"
  exit 1
fi
echo "✔ all ${#packages[@]} packages passed"
