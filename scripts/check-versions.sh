#!/bin/sh
# Checks that the apso plugin version is the same in all four manifests and is X.Y.Z.
# On success, prints only the version on stdout. On failure, prints ::error:: on stderr and exits 1.
# Usage: sh scripts/check-versions.sh (from any directory)
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG="$ROOT/plugins/apso/package.json"
PLUGIN="$ROOT/plugins/apso/.claude-plugin/plugin.json"
CURSOR="$ROOT/plugins/apso/.cursor-plugin/plugin.json"
MARKET="$ROOT/.claude-plugin/marketplace.json"

die() {
  echo "::error::$1" >&2
  exit 1
}

command -v jq >/dev/null 2>&1 || die "jq is required"

read_version() {
  # A suffix preserves trailing newlines when the shell captures jq output.
  jq -r "$1 | tostring + \"x\"" "$2" || die "cannot read $2"
}

pkg=$(read_version '.version' "$PKG") || exit 1
plugin=$(read_version '.version' "$PLUGIN") || exit 1
cursor=$(read_version '.version' "$CURSOR") || exit 1
count=$(jq '[.plugins[]? | select(.name == "apso")] | length' "$MARKET") || die "cannot read $MARKET"
[ "$count" = "1" ] || die "marketplace.json has $count apso entries, want 1"
market=$(read_version '.plugins[] | select(.name == "apso") | .version' "$MARKET") || exit 1
pkg=${pkg%x}
plugin=${plugin%x}
cursor=${cursor%x}
market=${market%x}

if [ "$pkg" != "$plugin" ] || [ "$pkg" != "$cursor" ] || [ "$pkg" != "$market" ]; then
  die "package.json=$pkg plugin.json=$plugin cursor plugin.json=$cursor marketplace.json=$market must agree"
fi

# A newline or any character other than a digit or a dot fails here, as does a missing field (null).
case "$pkg" in
  '' | *[!0-9.]*) die "Version '$pkg' is not valid semver (X.Y.Z)" ;;
esac
printf '%s\n' "$pkg" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "Version '$pkg' is not valid semver (X.Y.Z)"

printf '%s\n' "$pkg"
