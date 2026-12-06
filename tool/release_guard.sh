#!/usr/bin/env bash
# Version guard for the tag driven release workflow.
#
# usage: release_guard.sh <tag> [latest_release_tag] [--output <github_output>]
#
# Exits 0 when <tag> is a first release or strictly newer than the latest one,
# writes `version=` and `code=` lines to the output file (when given), and
# prints the reason on failure. Tag format is validated here as well so the
# rule can be tested without GitHub.
set -euo pipefail

tag="${1:?usage: release_guard.sh <tag> [latest_release_tag] [--output <file>]}"
latest="${2:-}"
output=""
if [ "${3:-}" = "--output" ]; then
  output="${4:?--output needs a file path}"
fi

fail() {
  echo "::error::$1"
  exit 1
}

if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  fail "tag '$tag' is not v<major>.<minor>.<patch>"
fi

version="${tag#v}"
IFS=. read -r major minor patch <<<"$version"
code=$(( major * 10000 + minor * 100 + patch ))
if [ -n "$output" ]; then
  printf 'version=%s\ncode=%s\n' "$version" "$code" >>"$output"
fi

# An empty value means "no release yet": the workflow asks the list endpoint,
# which answers `[]` on a first release instead of the 404 `releases/latest`
# returns. Both are normal and must not fail the run.
if [ -z "$latest" ]; then
  echo "no previous release; $tag is the first one"
  exit 0
fi

if [[ ! "$latest" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  fail "latest release '$latest' is not v<major>.<minor>.<patch>; compare versions by hand"
fi

previous="${latest#v}"
IFS=. read -r previous_major previous_minor previous_patch <<<"$previous"
previous_code=$(( previous_major * 10000 + previous_minor * 100 + previous_patch ))
if (( code <= previous_code )); then
  fail "$tag (versionCode $code) is not newer than the latest release $latest (versionCode $previous_code)"
fi
echo "$tag (versionCode $code) is newer than $latest (versionCode $previous_code)"
