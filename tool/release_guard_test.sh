#!/usr/bin/env bash
# Tests for tool/release_guard.sh. B4 was the 404 on a first release: the guard
# must accept an empty "latest" instead of failing the version check.
#
# usage: bash tool/release_guard_test.sh
set -uo pipefail

guard="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release_guard.sh"
failures=0
cases=0

run_case() {
  local name="$1"
  local expected_exit="$2"
  local tag="$3"
  local latest="$4"
  local expected_version="${5:-}"
  local expected_code="${6:-}"

  cases=$((cases + 1))
  local output
  output="$(mktemp)"
  bash "$guard" "$tag" "$latest" --output "$output" >/tmp/release_guard_test.log 2>&1
  local exit_code=$?
  local body
  body="$(cat "$output")"
  rm -f "$output"

  if [ "$exit_code" -ne "$expected_exit" ]; then
    echo "FAIL $name: exit $exit_code, expected $expected_exit"
    cat /tmp/release_guard_test.log
    failures=$((failures + 1))
    return
  fi
  if [ -n "$expected_version" ] && ! grep -qx "version=$expected_version" <<<"$body"; then
    echo "FAIL $name: missing version=$expected_version in: $body"
    failures=$((failures + 1))
    return
  fi
  if [ -n "$expected_code" ] && ! grep -qx "code=$expected_code" <<<"$body"; then
    echo "FAIL $name: missing code=$expected_code in: $body"
    failures=$((failures + 1))
    return
  fi
  echo "ok $name"
}

# A first release: the list endpoint returns nothing, the guard must pass.
run_case "first release passes" 0 v1.0.0 "" 1.0.0 10000
# Normal progression.
run_case "newer patch passes" 0 v1.0.1 v1.0.0 1.0.1 10001
# Numeric comparison, not string comparison: 1.10.0 > 1.9.0.
run_case "minor above nine passes" 0 v1.10.0 v1.9.0 1.10.0 11000
# Equal, older and malformed versions are rejected.
run_case "same version fails" 1 v1.2.3 v1.2.3
run_case "older version fails" 1 v1.2.2 v1.2.3
run_case "malformed latest fails" 1 v1.2.3 release-3
run_case "malformed tag fails" 1 1.2.3 v1.2.2

echo "$((cases - failures))/$cases cases passed"
if [ "$failures" -ne 0 ]; then
  exit 1
fi
