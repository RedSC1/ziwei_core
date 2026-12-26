#!/usr/bin/env bash
set -euo pipefail

# Coordinated releases: only a PR may use an unpublished stable core.
test ! -e pubspec_overrides.yaml
if dart pub get; then exit 0; fi
if [[ "$GITHUB_EVENT_NAME" != pull_request ]]; then exit 1; fi

required=$(awk '$1 == "ephemeris_lite:" {print $2}' pubspec.yaml)
[[ "$required" =~ ^\^[0-9]+\.[0-9]+\.[0-9]+$ ]]
required=${required#^}
# Never mask an unrelated solver failure with a source override.
curl -fsSL --retry 2 https://pub.dev/api/packages/ephemeris_lite |
  jq -e --arg v "$required" '
    def parts: split(".") | map(tonumber);
    (.latest.version | parts) < ($v | parts)' >/dev/null

repo=https://github.com/RedSC1/dart-ephemeris-lite.git
ref="refs/heads/$GITHUB_HEAD_REF"
git check-ref-format "$ref"
match=$(git ls-remote --heads "$repo" "$ref")
if [[ -z "$match" ]]; then ref=refs/heads/main; fi
core=$(mktemp -d "$RUNNER_TEMP/ephemeris.XXXXXXXX")
git -C "$core" init -q
git -C "$core" fetch --depth=1 --no-tags "$repo" "$ref"
git -C "$core" checkout -q --detach FETCH_HEAD
actual=$(awk '$1 == "version:" {print $2}' "$core/pubspec.yaml")
if [[ "$actual" != "$required" ]]; then
  echo "::error::Expected ephemeris_lite $required, found $actual on $ref"
  exit 1
fi
echo "Testing ephemeris_lite $actual from $ref at $(git -C "$core" rev-parse HEAD)"
printf 'dependency_overrides:\n  ephemeris_lite:\n    path: %s\n' "$core" > pubspec_overrides.yaml
dart pub get
