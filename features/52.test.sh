#!/bin/sh
# Checks for features/52.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/52.test.sh
# 52.1 and 52.2 need a case-insensitive TMPDIR and 52.3 a case-sensitive one.
# A check that needs the other filesystem type prints "skip" and does not fail.
cd "$(dirname "$0")/.." || exit 1
HOOK=plugins/apso/hooks/guard-autogen.sh
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
skip() { echo "skip $1 $2"; }
has() { printf '%s' "$1" | grep -qF -- "$2"; }
TMP=$(mktemp -d "${TMPDIR:-/tmp}/guard52.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
# Case behavior of the temporary directory, from a probe file.
: >"$TMP/probe"
if [ -f "$TMP/PROBE" ]; then fold=yes; else fold=no; fi
rm -f "$TMP/probe"
P="$TMP/project"
mkdir -p "$P" && echo '{"entities": []}' >"$P/.apsorc"
# send <json>: pipe the input to the hook; sets code and err.
send() {
  printf '%s' "$1" | sh "$HOOK" 2>"$TMP/err" >/dev/null
  code=$?
  err=$(cat "$TMP/err")
}
# input <tool_name> <file_path>: a one-line PreToolUse input.
input() {
  printf '{"session_id":"s1","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"file_path":"%s","old_string":"a","new_string":"b"}}' "$P" "$1" "$2"
}
# project <name> <printf format for .apsorc>: a new project directory in Q.
project() {
  Q="$TMP/$1"
  mkdir -p "$Q" && printf "$2" >"$Q/.apsorc"
}
# inq <tool_name> <file_path>: like input, with cwd Q.
inq() {
  printf '{"tool_name":"%s","cwd":"%s","tool_input":{"file_path":"%s"}}' "$1" "$Q" "$2"
}

t52_1() {
  [ "$fold" = yes ] || { skip 52.1 "TMPDIR is on a case-sensitive filesystem"; return; }
  send "$(input Edit "$P/src/Autogen/User/User.service.ts")"
  [ "$code" = 2 ] || { fail 52.1 "exit $code for src/Autogen, want 2"; return; }
  has "$err" "src/Autogen/User/User.service.ts" || { fail 52.1 "stderr lacks the path: $err"; return; }
  has "$err" "apso generate" || { fail 52.1 "stderr lacks apso generate: $err"; return; }
  send "$(input Edit "$P/SRC/AUTOGEN/x.ts")"
  [ "$code" = 2 ] || { fail 52.1 "exit $code for SRC/AUTOGEN, want 2"; return; }
  has "$err" "SRC/AUTOGEN/x.ts" || { fail 52.1 "stderr lacks the path: $err"; return; }
  has "$err" "src/extensions/" || { fail 52.1 "stderr lacks src/extensions/: $err"; return; }
  pass "52.1 Block Edit on a case variant of src/autogen on a case-insensitive filesystem"
}
t52_2() {
  [ "$fold" = yes ] || { skip 52.2 "TMPDIR is on a case-sensitive filesystem"; return; }
  project root-upper '{\n  "rootFolder": "Lib",\n  "entities": []\n}\n'
  send "$(inq Write "$Q/lib/AUTOGEN/User/User.entity.ts")"
  [ "$code" = 2 ] || { fail 52.2 "exit $code, want 2"; return; }
  has "$err" "lib/AUTOGEN/User/User.entity.ts" || { fail 52.2 "stderr lacks the path: $err"; return; }
  has "$err" "Lib/extensions/" || { fail 52.2 "stderr lacks Lib/extensions/: $err"; return; }
  pass "52.2 Block Write on a case variant of a custom rootFolder autogen directory on a case-insensitive filesystem"
}
t52_3() {
  [ "$fold" = no ] || { skip 52.3 "TMPDIR is on a case-insensitive filesystem"; return; }
  send "$(input Edit "$P/src/Autogen/User/User.service.ts")"
  [ "$code" = 0 ] || { fail 52.3 "exit $code, want 0"; return; }
  [ -z "$err" ] || { fail 52.3 "stderr is not empty: $err"; return; }
  pass "52.3 Allow Edit on a case variant path that is a different directory on a case-sensitive filesystem"
}
t52_4() {
  project next-line '{\n  "version": 2,\n  "rootFolder":\n    "lib",\n  "entities": []\n}\n'
  send "$(inq Edit "$Q/lib/autogen/User/User.entity.ts")"
  [ "$code" = 2 ] || { fail 52.4 "exit $code, want 2"; return; }
  has "$err" "lib/autogen/User/User.entity.ts" || { fail 52.4 "stderr lacks the path: $err"; return; }
  has "$err" "lib/extensions/" || { fail 52.4 "stderr lacks lib/extensions/: $err"; return; }
  printf '{\r\n  "rootFolder"\r\n  :\r\n  "lib"\r\n}\r\n' >"$Q/.apsorc"
  send "$(inq Edit "$Q/lib/autogen/User/User.entity.ts")"
  [ "$code" = 2 ] || { fail 52.4 "exit $code with CRLF on three lines, want 2"; return; }
  pass "52.4 Block Edit under a custom rootFolder when the rootFolder value starts on the next line"
}
t52_5() {
  project next-line-ext '{\n  "rootFolder":\n  "lib"\n}\n'
  send "$(inq Edit "$Q/lib/extensions/billing/billing.service.ts")"
  [ "$code" = 0 ] || { fail 52.5 "exit $code, want 0"; return; }
  [ -z "$err" ] || { fail 52.5 "stderr is not empty: $err"; return; }
  pass "52.5 Allow Edit under lib/extensions when the rootFolder value starts on the next line"
}
t52_6() {
  n=0
  for c in '{"rootFolder": 5}' '{"rootFolder": null}' '{"rootFolder": ["lib"]}' '{"rootFolder": {"path": "lib"}}' \
    '{"entities": [{"name": "User", "rootFolder": "lib"}]}' '{"entities": {"User": {"rootFolder": "lib"}}}'; do
    n=$((n + 1))
    project "non-string-$n" "$c"
    send "$(inq Edit "$Q/lib/autogen/x.ts")"
    [ "$code" = 0 ] || { fail 52.6 "exit $code for lib/autogen with $c, want 0"; return; }
    send "$(inq Edit "$Q/src/autogen/x.ts")"
    [ "$code" = 2 ] || { fail 52.6 "exit $code for src/autogen with $c, want 2"; return; }
  done
  pass "52.6 Allow Edit under a custom folder when rootFolder is not a top-level string"
}
t52_7() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null 2>&1 || { fail 52.7 "$f is not valid JSON"; return; }
  done
  out=$(python3 -c 'import json, re
p = [json.load(open(f))["version"] for f in ("plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json")]
p += [x["version"] for x in json.load(open(".claude-plugin/marketplace.json"))["plugins"] if x["name"] == "apso"]
if len(p) != 4 or len(set(p)) != 1 or not re.fullmatch(r"\d+\.\d+\.\d+", p[0]): print("versions are " + " ".join(p))
elif tuple(int(x) for x in p[0].split(".")) < (0, 9, 1): print("version " + p[0] + " is below 0.9.1")' 2>&1)
  [ -z "$out" ] || { fail 52.7 "$out"; return; }
  pass "52.7 The plugin version is higher than before and the same in every manifest"
}
t52_8() {
  out=$(sh features/49.test.sh 2>&1)
  c=$?
  [ "$c" = 0 ] || { fail 52.8 "features/49.test.sh exits $c: $out"; return; }
  printf '%s\n' "$out" | grep -q '^FAIL' && { fail 52.8 "features/49.test.sh has a FAIL line: $out"; return; }
  pass "52.8 The checks for issue 49 still pass"
}
t52_1; t52_2; t52_3; t52_4; t52_5; t52_6; t52_7; t52_8
[ "$fails" -eq 0 ]
