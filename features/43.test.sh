#!/bin/sh
# Checks for features/43.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/43.test.sh
cd "$(dirname "$0")/.." || exit 1
SKILL=plugins/apso/skills/auth-setup/SKILL.md
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
# Text of a markdown section, from its heading to the next heading of the same or higher level.
section() {
  awk -v h="$1" 'BEGIN { lvl = match(h, /[^#]/) - 1 }
    /^```/ { fence = !fence }
    index($0, h) == 1 { on = 1; print; next }
    on && !fence && /^#+ / { if (match($0, /[^#]/) - 1 <= lvl) exit }
    on { print }' "$SKILL"
}
has() { printf '%s' "$1" | grep -qF -- "$2"; }

t43_1() {
  v=$(section "### Step 6: Verify")
  curl_line=$(printf '%s\n' "$v" | grep -n 'curl http://localhost:3001/verifications' | cut -d: -f1)
  cmd_line=$(printf '%s\n' "$v" | grep -nx 'apso test access' | head -1 | cut -d: -f1)
  [ -n "$curl_line" ] && [ -n "$cmd_line" ] && [ "$cmd_line" -gt "$curl_line" ] || { fail 43.1 "no apso test access line after the curl checks"; return; }
  printf '%s\n' "$v" | grep -q '^ok  ' || { fail 43.1 "no step line starting 'ok  '"; return; }
  printf '%s\n' "$v" | grep -q '^R0 ' || { fail 43.1 "no R0 rule line"; return; }
  printf '%s\n' "$v" | grep -q '^Access rules passed\.' || { fail 43.1 "no 'Access rules passed.' line"; return; }
  pass "43.1 Verify step runs apso test access with one example run"
}
t43_2() {
  v=$(section "### Step 6: Verify")
  has "$v" "exits 1" || { fail 43.2 "exit 1 not stated"; return; }
  has "$v" "Failed cases:" || { fail 43.2 "Failed cases: not named"; return; }
  has "$v" "until it exits 0" || { fail 43.2 "rerun until exit 0 not stated"; return; }
  has "$v" "build, start or database problem" || { fail 43.2 "FAIL step guidance missing"; return; }
  pass "43.2 a failed access run is not reported as done"
}
t43_3() {
  v=$(section "### Step 6: Verify")
  for s in "@apso/cli\` 0.49.0 or later" "--json" "--verbose" "PGlite" "DATABASE_URL" "two test tenants" "never a shared or production"; do
    has "$v" "$s" || { fail 43.3 "missing: $s"; return; }
  done
  pass "43.3 version gate, flags and database per language"
}
t43_4() {
  v=$(section "## Roles, permissions and agent access")
  has "$v" "run \`apso test access\`" || { fail 43.4 "no apso test access pointer"; return; }
  for k in permissions scopeBy mcp; do has "$v" "\`$k\`" || { fail 43.4 "missing $k"; return; }; done
  pass "43.4 roles section points to apso test access"
}
t43_5() {
  for g in plugins/apso/evals/auth-setup-betterauth/graders/apso-setup-steps.md plugins/apso/evals/api-builder-local/graders/apso-steps.md; do
    grep -qF '`apso test access`' "$g" || { fail 43.5 "$g lacks apso test access"; return; }
  done
  sh scripts/pre-commit-evals.sh auth-setup-betterauth || { fail 43.5 "eval auth-setup-betterauth failed"; return; }
  pass "43.5 graders accept apso test access and the auth-setup-betterauth eval passes"
}
t43_6() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null || { fail 43.6 "$f is not valid JSON"; return; }
  done
  v=$(python3 -c 'import json
p=[json.load(open(f))["version"] for f in ("plugins/apso/.claude-plugin/plugin.json","plugins/apso/.cursor-plugin/plugin.json","plugins/apso/package.json")]
p+=[x["version"] for x in json.load(open(".claude-plugin/marketplace.json"))["plugins"] if x["name"]=="apso"]
print(" ".join(p))')
  [ "$v" = "0.8.10 0.8.10 0.8.10 0.8.10" ] || { fail 43.6 "versions are $v"; return; }
  pass "43.6 plugin version is 0.8.10 in every manifest"
}
t43_1; t43_2; t43_3; t43_4; t43_5; t43_6
[ "$fails" -eq 0 ]
