#!/bin/sh
# Checks for features/49.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/49.test.sh
cd "$(dirname "$0")/.." || exit 1
HOOK=plugins/apso/hooks/guard-autogen.sh
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
has() { printf '%s' "$1" | grep -qF -- "$2"; }
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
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

t49_1() {
  send "$(input Edit "$P/src/autogen/User/User.service.ts")"
  [ "$code" = 2 ] || { fail 49.1 "exit $code, want 2"; return; }
  has "$err" "src/autogen/User/User.service.ts" || { fail 49.1 "stderr lacks the relative path: $err"; return; }
  has "$err" "$P" && { fail 49.1 "stderr names the project path: $err"; return; }
  pass "49.1 Block Edit on a file under src/autogen"
}
t49_2() {
  send "$(input Write "$P/app/autogen/models/user.py")"
  [ "$code" = 2 ] || { fail 49.2 "exit $code, want 2"; return; }
  has "$err" "app/autogen/models/user.py" || { fail 49.2 "stderr lacks the path: $err"; return; }
  has "$err" "app/extensions/" || { fail 49.2 "stderr lacks app/extensions/: $err"; return; }
  pass "49.2 Block Write on a file under app/autogen in a Python project"
}
t49_3() {
  send "$(input Write "$P/autogen/handlers/user.go")"
  [ "$code" = 2 ] || { fail 49.3 "exit $code, want 2"; return; }
  has "$err" "autogen/handlers/user.go" || { fail 49.3 "stderr lacks the path: $err"; return; }
  pass "49.3 Block Write on a file under autogen in a Go project"
}
t49_4() {
  send "$(input Edit "$P/src/extensions/billing/billing.service.ts")"
  [ "$code" = 0 ] || { fail 49.4 "exit $code, want 0"; return; }
  [ -z "$err" ] || { fail 49.4 "stderr is not empty: $err"; return; }
  pass "49.4 Allow Edit on a file under src/extensions"
}
t49_5() {
  send "$(input Write "$P/README.md")"
  [ "$code" = 0 ] || { fail 49.5 "exit $code, want 0"; return; }
  [ -z "$err" ] || { fail 49.5 "stderr is not empty: $err"; return; }
  pass "49.5 Allow Write on a file outside the generated directories"
}
t49_6() {
  send "$(input Edit "$P/src/autogen/User/User.entity.ts")"
  [ "$code" = 2 ] || { fail 49.6 "exit $code, want 2"; return; }
  for s in ".apsorc" "apso generate" "overwrites" "src/extensions/"; do
    has "$err" "$s" || { fail 49.6 "stderr lacks $s: $err"; return; }
  done
  pass "49.6 Block message names .apsorc, apso generate and the extensions directory"
}
t49_7() {
  Q="$TMP/second"
  mkdir -p "$Q"
  d="$Q"
  while [ -n "$d" ]; do
    [ -f "$d/.apsorc" ] && { fail 49.7 "$d holds a .apsorc; cannot test"; return; }
    d=${d%/*}
  done
  [ -f /.apsorc ] && { fail 49.7 "/.apsorc exists; cannot test"; return; }
  send "$(input Edit "$Q/src/autogen/x.ts")"
  [ "$code" = 0 ] || { fail 49.7 "exit $code, want 0"; return; }
  pass "49.7 Allow Edit under autogen in a project with no .apsorc"
}
t49_8() {
  f=plugins/apso/hooks/hooks.json
  python3 -m json.tool "$f" >/dev/null 2>&1 || { fail 49.8 "$f is not valid JSON"; return; }
  out=$(python3 -c 'import json, sys
h = json.load(open(sys.argv[1]))["hooks"]
want = {"matcher": "Edit|Write", "hooks": [{"type": "command", "command": "sh \"${CLAUDE_PLUGIN_ROOT}/hooks/guard-autogen.sh\""}]}
pre = h.get("PreToolUse", [])
if sum(1 for e in pre if e == want) != 1: print("no single PreToolUse entry " + json.dumps(want) + " in " + json.dumps(pre))
ss = [{"hooks": [{"type": "command", "command": "sh \"${CLAUDE_PLUGIN_ROOT}/hooks/check-cli.sh\""}]}]
if h.get("SessionStart") != ss: print("SessionStart changed: " + json.dumps(h.get("SessionStart")))' "$f" 2>&1)
  [ -z "$out" ] || { fail 49.8 "$out"; return; }
  pass "49.8 hooks.json registers the guard for Edit and Write"
}
t49_9() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null 2>&1 || { fail 49.9 "$f is not valid JSON"; return; }
  done
  out=$(python3 -c 'import json, re
p = [json.load(open(f))["version"] for f in ("plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json")]
p += [x["version"] for x in json.load(open(".claude-plugin/marketplace.json"))["plugins"] if x["name"] == "apso"]
if len(p) != 4 or len(set(p)) != 1 or not re.fullmatch(r"\d+\.\d+\.\d+", p[0]): print("versions are " + " ".join(p))
elif tuple(int(x) for x in p[0].split(".")) < (0, 9, 0): print("version " + p[0] + " is below 0.9.0")' 2>&1)
  [ -z "$out" ] || { fail 49.9 "$out"; return; }
  pass "49.9 The plugin version is 0.9.0 or later and the same in every manifest"
}
t49_10() {
  R="$TMP/autogen/worktree"
  mkdir -p "$R" && echo '{}' >"$R/.apsorc"
  send "$(input Edit "$R/src/autogen/x.ts")"
  [ "$code" = 2 ] || { fail 49.10 "exit $code, want 2"; return; }
  has "$err" "src/autogen/x.ts" || { fail 49.10 "stderr lacks the path: $err"; return; }
  pass "49.10 Block a generated file in a worktree whose parent directory is named autogen"
}
t49_11() {
  for p in "$P/src/extensions/autogen/helper.ts" "$P/src/autogen-helpers/x.ts" "$P/src/autogen.ts"; do
    send "$(input Edit "$p")"
    [ "$code" = 0 ] || { fail 49.11 "exit $code for $p, want 0"; return; }
  done
  pass "49.11 Allow paths that only look like a generated directory"
}
t49_12() {
  send "$(input Write "$P/src/extensions/../autogen/new/x.ts")"
  [ "$code" = 2 ] || { fail 49.12 "exit $code, want 2"; return; }
  has "$err" "src/autogen/new/x.ts" || { fail 49.12 "stderr lacks the normalized path: $err"; return; }
  pass "49.12 Block a path that reaches src/autogen through dot segments"
}
t49_13() {
  L="$TMP/custom"
  mkdir -p "$L" && printf '{\n  "version": 2,\n  "rootFolder": "lib",\n  "entities": []\n}\n' >"$L/.apsorc"
  send "$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$L/lib/autogen/User/User.entity.ts")"
  [ "$code" = 2 ] || { fail 49.13 "exit $code, want 2"; return; }
  has "$err" "lib/extensions/" || { fail 49.13 "stderr lacks lib/extensions/: $err"; return; }
  pass "49.13 Block a generated directory under a custom rootFolder"
}
t49_14() {
  send "$(printf '{\n  "tool_input": {\n    "file_path": "%s",\n    "content": "x = {\\"file_path\\": \\"%s\\"}\\n"\n  },\n  "tool_name": "Write",\n  "cwd": "%s"\n}\n' "$P/src/extensions/my file.ts" "$P/src/autogen/x.ts" "$P")"
  [ "$code" = 0 ] || { fail 49.14 "exit $code for the extensions file, want 0"; return; }
  send "$(printf '{\n  "session_id": "s1",\n  "tool_name": "Write",\n  "tool_input": {\n    "content": "{\\"file_path\\": \\"%s\\", \\"tool_name\\": \\"Read\\"}",\n    "file_path": "%s"\n  }\n}\n' "$P/README.md" "$P/src/autogen/x.ts")"
  [ "$code" = 2 ] || { fail 49.14 "exit $code for the autogen file, want 2"; return; }
  pass "49.14 Read the right fields from a multi-line input with text that looks like a field"
}
t49_15() {
  send "$(input Read "$P/src/autogen/x.ts")"
  [ "$code" = 0 ] || { fail 49.15 "exit $code for Read, want 0"; return; }
  send ""
  [ "$code" = 0 ] || { fail 49.15 "exit $code for empty input, want 0"; return; }
  send "not json"
  [ "$code" = 0 ] || { fail 49.15 "exit $code for not json, want 0"; return; }
  pass "49.15 Fail open on other tools and on input the hook cannot read"
}
t49_1; t49_2; t49_3; t49_4; t49_5; t49_6; t49_7; t49_8; t49_9; t49_10; t49_11; t49_12; t49_13; t49_14; t49_15
[ "$fails" -eq 0 ]
