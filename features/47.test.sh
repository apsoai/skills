#!/bin/sh
# Checks for features/47.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/47.test.sh [47.N ...]
# With scenario IDs, only those checks run. features/47.test.mjs runs each one.
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

# Paths in the npm pack file list for the package in $1, one per line.
pack_list() {
  (cd "$1" && npm pack --dry-run --json 2>/dev/null) |
    python3 -c 'import json, sys
for f in json.load(sys.stdin)[0]["files"]: print(f["path"])'
}
# Git-tracked paths under plugins/apso/$1 with a mode in $2 (regex), relative to plugins/apso.
tracked() {
  git ls-files -s -- "plugins/apso/$1" | awk -v m="$2" '$1 ~ m { sub(/^[^\t]*\t/, ""); sub(/^plugins\/apso\//, ""); print }'
}
# Prints each line of $1 that is not a line of $2.
missing() {
  printf '%s\n' "$1" | while IFS= read -r p; do
    [ -z "$p" ] && continue
    printf '%s\n' "$2" | grep -qxF -- "$p" || echo "$p"
  done
}

PACK=$(pack_list plugins/apso)

t47_1() {
  [ -n "$PACK" ] || { fail 47.1 "npm pack gave no file list"; return; }
  cases=$(tracked evals/ '^(100644|100755)$' | awk -F/ 'NF > 2 { print $2 }' | sort -u)
  [ -n "$cases" ] || { fail 47.1 "git tracks no eval cases"; return; }
  for c in $cases; do
    git ls-files --error-unmatch "plugins/apso/evals/$c/prompt.md" >/dev/null 2>&1 || continue
    printf '%s\n' "$PACK" | grep -qxF "evals/$c/prompt.md" || { fail 47.1 "evals/$c/prompt.md not packed"; return; }
  done
  graders=$(tracked evals/ '^(100644|100755)$' | grep -E '^evals/[^/]+/graders/[^/]+\.md$')
  [ -n "$graders" ] || { fail 47.1 "git tracks no grader files"; return; }
  m=$(missing "$graders" "$PACK")
  [ -z "$m" ] || { fail 47.1 "graders not packed: $(echo "$m" | head -3 | tr '\n' ' ')"; return; }
  m=$(missing "$(tracked evals/ '^(100644|100755)$')" "$PACK")
  [ -z "$m" ] || { fail 47.1 "eval files not packed: $(echo "$m" | head -3 | tr '\n' ' ')"; return; }
  pass "47.1 each eval case's prompt and graders are in the packed tarball"
}
t47_2() {
  files=$(tracked skills/ '^(100644|100755)$'; tracked references/ '^(100644|100755)$')
  [ -n "$files" ] || { fail 47.2 "git tracks no skills or references files"; return; }
  m=$(missing "$files" "$PACK")
  [ -z "$m" ] || { fail 47.2 "not packed: $(echo "$m" | head -3 | tr '\n' ' ')"; return; }
  for f in .claude-plugin/plugin.json .cursor-plugin/plugin.json .mcp.json README.md package.json; do
    printf '%s\n' "$PACK" | grep -qxF "$f" || { fail 47.2 "$f not packed"; return; }
  done
  pass "47.2 skills, references and manifests stay in the packed tarball"
}
t47_3() {
  refs=$(tracked evals/ '^120000$' | grep -E '^evals/[^/]+/refs$')
  [ -n "$refs" ] || { fail 47.3 "git tracks no evals/<case>/refs symlink"; return; }
  for r in $refs; do
    if printf '%s\n' "$PACK" | grep -q -- "^$r"; then fail 47.3 "$r is packed"; return; fi
  done
  pass "47.3 each eval case's refs symlink stays out of the packed tarball"
}
t47_4() {
  d="$TMP/t47_4"
  mkdir -p "$d" && cp -RP plugins/apso "$d/apso" || { fail 47.4 "copy failed"; return; }
  mkdir -p "$d/apso/evals/results/run-1" && echo out > "$d/apso/evals/results/run-1/output.txt"
  p=$(pack_list "$d/apso")
  [ -n "$p" ] || { fail 47.4 "npm pack gave no file list"; return; }
  if printf '%s\n' "$p" | grep -q '^evals/results/'; then fail 47.4 "evals/results/ is packed"; return; fi
  printf '%s\n' "$p" | grep -qxF evals/billing-stripe/prompt.md || { fail 47.4 "evals/billing-stripe/prompt.md not packed"; return; }
  pass "47.4 local eval results stay out of the packed tarball"
}
t47_5() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null || { fail 47.5 "$f is not valid JSON"; return; }
  done
  v=$(python3 -c 'import json, re
p=[json.load(open(f))["version"] for f in ("plugins/apso/.claude-plugin/plugin.json","plugins/apso/.cursor-plugin/plugin.json","plugins/apso/package.json")]
p+=[x["version"] for x in json.load(open(".claude-plugin/marketplace.json"))["plugins"] if x["name"]=="apso"]
ok = len(p) == 4 and len(set(p)) == 1 and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", p[0]) and tuple(map(int, p[0].split("."))) >= (0, 8, 12)
print(p[0] if ok else "bad " + " ".join(p))')
  case "$v" in bad*|"") fail 47.5 "versions: $v"; return ;; esac
  [ -f scripts/check-versions.sh ] || { fail 47.5 "scripts/check-versions.sh is missing"; return; }
  out=$(sh scripts/check-versions.sh 2>/dev/null) || { fail 47.5 "check-versions.sh failed"; return; }
  [ "$out" = "$v" ] || { fail 47.5 "check-versions.sh printed '$out', want '$v'"; return; }
  pass "47.5 plugin version $v is the same in every manifest"
}
# Makes a temp tree in $1 with the version script and the four manifests.
version_tree() {
  mkdir -p "$1/scripts" "$1/plugins/apso/.claude-plugin" "$1/plugins/apso/.cursor-plugin" "$1/.claude-plugin" || return 1
  cp scripts/check-versions.sh "$1/scripts/" 2>/dev/null || return 1
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    cp "$f" "$1/$f" || return 1
  done
}
# Sets version $3 in file $2 of tree $1 (the apso entry for the marketplace).
set_version() {
  python3 - "$1/$2" "$3" <<'EOF'
import json, sys
path, v = sys.argv[1], sys.argv[2]
d = json.load(open(path))
if path.endswith(".claude-plugin/marketplace.json") and "plugins" in d:
    for x in d["plugins"]:
        if x["name"] == "apso": x["version"] = v
else:
    d["version"] = v
json.dump(d, open(path, "w"), indent=2)
EOF
}
# Runs the copied check in tree $1; sets rc and err.
run_check() {
  rc=0
  sh "$1/scripts/check-versions.sh" >"$1/out" 2>"$1/err" || rc=$?
  err=$(cat "$1/err")
}
t47_6() {
  d="$TMP/t47_6"
  version_tree "$d" || { fail 47.6 "no scripts/check-versions.sh to copy"; return; }
  set_version "$d" plugins/apso/package.json 99.99.99
  run_check "$d"
  [ "$rc" -eq 1 ] || { fail 47.6 "exit $rc, want 1"; return; }
  case "$err" in *::error::*) ;; *) fail 47.6 "stderr lacks ::error::"; return ;; esac
  case "$err" in *package.json=99.99.99*) ;; *) fail 47.6 "stderr lacks package.json=99.99.99"; return ;; esac
  pass "47.6 the version check fails when package.json disagrees"
}
t47_7() {
  d="$TMP/t47_7"
  version_tree "$d" || { fail 47.7 "no scripts/check-versions.sh to copy"; return; }
  set_version "$d" plugins/apso/.cursor-plugin/plugin.json 99.99.99
  run_check "$d"
  [ "$rc" -eq 1 ] || { fail 47.7 "exit $rc, want 1"; return; }
  case "$err" in *::error::*) ;; *) fail 47.7 "stderr lacks ::error::"; return ;; esac
  pass "47.7 the version check fails when only the Cursor manifest disagrees"
}
t47_8() {
  d="$TMP/t47_8"
  version_tree "$d" || { fail 47.8 "no scripts/check-versions.sh to copy"; return; }
  with_newline=$(printf '0.8.12\nx')
  for invalid in 0.8.12-rc.1 "${with_newline%x}"; do
    for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
      set_version "$d" "$f" "$invalid"
    done
    run_check "$d"
    [ "$rc" -eq 1 ] || { fail 47.8 "exit $rc, want 1"; return; }
    case "$err" in *::error::*) ;; *) fail 47.8 "stderr lacks ::error::"; return ;; esac
  done
  pass "47.8 the version check fails on a shared version that is not X.Y.Z"
}
if [ "$#" -gt 0 ]; then
  for id in "$@"; do
    case "$id" in
      47.[1-8]) "t47_${id#47.}" ;;
      *) fail "$id" "unknown scenario ID" ;;
    esac
  done
else
  t47_1; t47_2; t47_3; t47_4; t47_5; t47_6; t47_7; t47_8
fi
[ "$fails" -eq 0 ]
