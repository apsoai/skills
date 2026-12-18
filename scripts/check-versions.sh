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

pkg=$(jq -r '.version' "$PKG") || die "cannot read $PKG"
plugin=$(jq -r '.version' "$PLUGIN") || die "cannot read $PLUGIN"
cursor=$(jq -r '.version' "$CURSOR") || die "cannot read $CURSOR"
count=$(jq '[.plugins[]? | select(.name == "apso")] | length' "$MARKET") || die "cannot read $MARKET"
[ "$count" = "1" ] || die "marketplace.json has $count apso entries, want 1"
market=$(jq -r '.plugins[] | select(.name == "apso") | .version' "$MARKET") || die "cannot read $MARKET"

if [ "$pkg" != "$plugin" ] || [ "$pkg" != "$cursor" ] || [ "$pkg" != "$market" ]; then
  die "package.json=$pkg plugin.json=$plugin cursor plugin.json=$cursor marketplace.json=$market must agree"
fi

# A newline or any character other than a digit or a dot fails here, as does a missing field (null).
case "$pkg" in
  '' | *[!0-9.]*) die "Version '$pkg' is not valid semver (X.Y.Z)" ;;
esac
printf '%s\n' "$pkg" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "Version '$pkg' is not valid semver (X.Y.Z)"

printf '%s\n' "$pkg"
