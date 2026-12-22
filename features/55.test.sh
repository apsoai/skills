#!/bin/sh
# Checks for features/55.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/55.test.sh
cd "$(dirname "$0")/.." || exit 1
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
skip() { echo "SKIP $1: $2"; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cli55.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

# Build a bin directory that holds cat and no apso executable.
NO_APSO="$TMP/no-apso"
mkdir -p "$NO_APSO"
ln -s "$(command -v cat)" "$NO_APSO/cat"

# Build a bin directory that holds an executable apso stub.
WITH_APSO="$TMP/with-apso"
mkdir -p "$WITH_APSO"
cat >"$WITH_APSO/apso" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$WITH_APSO/apso"

EXPECTED_FILES="plugins/apso/.mcp.json
plugins/apso/hooks/check-cli.sh
plugins/apso/skills/api-builder/SKILL.md
plugins/apso/skills/audit-trail/SKILL.md
plugins/apso/skills/auth-entities/SKILL.md
plugins/apso/skills/auth-setup/SKILL.md
plugins/apso/skills/billing-subscription/SKILL.md
plugins/apso/skills/domain-events/SKILL.md
plugins/apso/skills/file-storage/SKILL.md
plugins/apso/skills/hierarchical-data/SKILL.md
plugins/apso/skills/multi-tenancy/SKILL.md
plugins/apso/skills/notification-system/SKILL.md
plugins/apso/skills/schema-designer/SKILL.md
plugins/apso/skills/schema-review/SKILL.md
plugins/apso/skills/soft-delete/SKILL.md
plugins/apso/skills/tagging-taxonomy/SKILL.md
plugins/apso/skills/workflow-state/SKILL.md"

t55_1() {
  matches=$(rg --hidden -n '@apso/cli@\^1\.4' plugins/apso 2>"$TMP/rg1.err")
  rc=$?
  [ "$rc" -eq 0 ] || { fail 55.1 "rg exited $rc (expected 0): $(cat "$TMP/rg1.err")"; return; }
  total=$(printf '%s\n' "$matches" | wc -l | tr -d ' ')
  [ "$total" -eq 18 ] || { fail 55.1 "found $total matches, expected 18"; return; }
  files=$(rg --hidden -l '@apso/cli@\^1\.4' plugins/apso | LC_ALL=C sort)
  expected_sorted=$(printf '%s\n' "$EXPECTED_FILES" | LC_ALL=C sort)
  [ "$files" = "$expected_sorted" ] || { fail 55.1 "matched files differ: $files"; return; }
  auth_count=$(rg -n '@apso/cli@\^1\.4' plugins/apso/skills/auth-setup/SKILL.md | wc -l | tr -d ' ')
  [ "$auth_count" -eq 2 ] || { fail 55.1 "auth-setup has $auth_count matches, expected 2"; return; }
  pass "55.1 Update every @apso/cli@^0.59 pin in plugins/apso to @apso/cli@^1.4"
}

t55_2() {
  sh -n plugins/apso/hooks/check-cli.sh 2>"$TMP/shn.err" || { fail 55.2 "sh -n failed: $(cat "$TMP/shn.err")"; return; }
  out=$(PATH="$NO_APSO" /bin/sh plugins/apso/hooks/check-cli.sh 2>"$TMP/h2.err")
  rc=$?
  [ "$rc" -eq 0 ] || { fail 55.2 "hook exited $rc: $(cat "$TMP/h2.err")"; return; }
  err=$(printf '%s' "$out" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception as exc:
    print(f"invalid JSON: {exc}")
    sys.exit(0)
ctx = data.get("hookSpecificOutput", {}).get("additionalContext", "")
if "npx -y @apso/cli@^1.4 <command>" not in ctx:
    print(f"missing fallback string in additionalContext: {ctx!r}")
')
  [ -z "$err" ] || { fail 55.2 "$err"; return; }
  pass "55.2 Emit the @apso/cli@^1.4 fallback range from check-cli.sh when apso is absent"
}

t55_3() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null 2>&1 || { fail 55.3 "$f is not valid JSON"; return; }
  done
  err=$(python3 -c '
import json, re
paths = (
    "plugins/apso/.claude-plugin/plugin.json",
    "plugins/apso/.cursor-plugin/plugin.json",
    "plugins/apso/package.json",
)
versions = [json.load(open(p))["version"] for p in paths]
market = json.load(open(".claude-plugin/marketplace.json"))
versions += [x["version"] for x in market["plugins"] if x["name"] == "apso"]
if len(versions) != 4 or len(set(versions)) != 1 or not re.fullmatch(r"\d+\.\d+\.\d+", versions[0]):
    print("versions are " + " ".join(versions))
elif tuple(int(part) for part in versions[0].split(".")) < (0, 9, 2):
    print("version " + versions[0] + " is below 0.9.2")
')
  [ -z "$err" ] || { fail 55.3 "$err"; return; }
  pass "55.3 The plugin version is higher than before and the same in every manifest"
}

t55_4() {
  out=$(rg --hidden -n '@apso/cli@\^?0\.' plugins/apso 2>"$TMP/rg4.err")
  rc=$?
  if [ "$rc" -eq 0 ]; then
    fail 55.4 "found 0.x pins: $out"
    return
  fi
  if [ "$rc" -ne 1 ]; then
    fail 55.4 "rg exited $rc: $(cat "$TMP/rg4.err")"
    return
  fi
  pass "55.4 Reject any remaining @apso/cli 0.x pin under plugins/apso"
}

t55_5() {
  out=$(PATH="$WITH_APSO:$PATH" sh plugins/apso/hooks/check-cli.sh 2>"$TMP/h5.err")
  rc=$?
  err=$(cat "$TMP/h5.err")
  [ "$rc" -eq 0 ] || { fail 55.5 "hook exited $rc"; return; }
  [ -z "$out" ] || { fail 55.5 "stdout is not empty: $out"; return; }
  [ -z "$err" ] || { fail 55.5 "stderr is not empty: $err"; return; }
  pass "55.5 Emit no output from check-cli.sh when apso is on PATH"
}

t55_6() {
  err=$(python3 -c '
import pathlib, re
skills = sorted(pathlib.Path("plugins/apso/skills").glob("*/SKILL.md"))
matched = 0
problems = []
for path in skills:
    text = path.read_text(encoding="utf-8")
    for lineno, line in enumerate(text.splitlines(), 1):
        if "schema validate --local" in line and "npx -y @apso/cli@" in line:
            matched += 1
            if not re.search(r"\b0\.50\b", line):
                problems.append(f"{path}:{lineno} lacks 0.50")
if matched != 15:
    problems.append(f"found {matched} validation fallback lines, expected 15")
auth = pathlib.Path("plugins/apso/skills/auth-setup/SKILL.md").read_text(encoding="utf-8")
if "`apso test access` needs `@apso/cli` 0.49.0 or later" not in auth:
    problems.append("auth-setup/SKILL.md lacks 0.49.0 or later note for apso test access")
if problems:
    print("; ".join(problems))
')
  [ -z "$err" ] || { fail 55.6 "$err"; return; }
  pass "55.6 Keep minimum CLI version text accurate for schema validate and apso test access"
}

t55_7() {
  python3 -m json.tool plugins/apso/.mcp.json >/dev/null 2>&1 || { fail 55.7 "plugins/apso/.mcp.json is not valid JSON"; return; }
  hook_json=$(PATH="$NO_APSO" /bin/sh plugins/apso/hooks/check-cli.sh 2>"$TMP/h7.err")
  rc=$?
  [ "$rc" -eq 0 ] || { fail 55.7 "check-cli.sh exited $rc: $(cat "$TMP/h7.err")"; return; }
  err=$(HOOK_JSON="$hook_json" python3 -c '
import json, os, pathlib, re
mcp = json.load(open("plugins/apso/.mcp.json"))
mcp_spec = mcp["mcpServers"]["apso"]["args"][0]
ctx = json.loads(os.environ["HOOK_JSON"])["hookSpecificOutput"]["additionalContext"]
hook_specs = re.findall(r"npx -y (@apso/cli@[^\s]+)", ctx)
if len(hook_specs) != 1:
    print(f"expected 1 hook specifier, found {hook_specs!r}")
elif mcp_spec != "@apso/cli@^1.4" or hook_specs[0] != "@apso/cli@^1.4":
    print(f"specifiers are mcp={mcp_spec!r} hook={hook_specs[0]!r}")
elif re.search(r"@apso/cli@\^?0\.", mcp_spec) or re.search(r"@apso/cli@\^?0\.", hook_specs[0]):
    print(f"0.x specifier found: mcp={mcp_spec!r} hook={hook_specs[0]!r}")
elif re.search(r"@apso/cli@\^?0\.", pathlib.Path("plugins/apso/hooks/check-cli.sh").read_text(encoding="utf-8")):
    print("check-cli.sh source contains a 0.x specifier")
')
  [ -z "$err" ] || { fail 55.7 "$err"; return; }
  pass "55.7 Prevent .mcp.json and check-cli.sh from selecting a 0.x @apso/cli package"
}

t55_8() {
  range_json=$(npm view --fetch-retries=1 --fetch-retry-mintimeout=500 --fetch-retry-maxtimeout=1000 --fetch-timeout=10000 '@apso/cli@^1.4' version --json 2>"$TMP/npm_range.err")
  range_rc=$?
  versions_json=$(npm view --fetch-retries=1 --fetch-retry-mintimeout=500 --fetch-retry-maxtimeout=1000 --fetch-timeout=10000 @apso/cli versions --json 2>"$TMP/npm_all.err")
  versions_rc=$?
  if [ "$range_rc" -ne 0 ] || [ "$versions_rc" -ne 0 ]; then
    combined_err=$(cat "$TMP/npm_range.err" "$TMP/npm_all.err")
    if printf '%s' "$combined_err" | grep -Eqi 'ENOTFOUND|EAI_AGAIN|ECONNREFUSED|ECONNRESET|ETIMEDOUT|fetch failed|network|getaddrinfo|socket hang up|ENETUNREACH'; then
      skip 55.8 "npm registry unavailable"
      return
    fi
    fail 55.8 "npm view failed: $combined_err"
    return
  fi
  ver_err=$(RANGE_JSON="$range_json" VERSIONS_JSON="$versions_json" python3 -c '
import json, os, re
rv = json.loads(os.environ["RANGE_JSON"])
if isinstance(rv, str):
    rv = [rv]
av = json.loads(os.environ["VERSIONS_JSON"])
if isinstance(av, str):
    av = [av]
one_x = [v for v in av if re.fullmatch(r"1\.\d+\.\d+", v)]
if not one_x:
    print("no stable 1.x versions published")
else:
    highest = max(one_x, key=lambda v: tuple(int(x) for x in v.split(".")))
    if highest not in rv:
        print(f"^1.4 matched {rv!r}, highest published 1.x is {highest}")
')
  [ -z "$ver_err" ] || { fail 55.8 "$ver_err"; return; }

  valid_dir="$TMP/valid-proj"
  invalid_dir="$TMP/invalid-proj"
  mkdir -p "$valid_dir" "$invalid_dir"
  cat >"$valid_dir/.apsorc" <<'EOF'
{
  "version": 2,
  "rootFolder": "src",
  "language": "typescript",
  "apiType": "rest",
  "entities": [
    {
      "name": "User",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "email", "type": "text", "length": 255 }
      ]
    }
  ]
}
EOF
  printf '{invalid json\n' >"$invalid_dir/.apsorc"

  (cd "$valid_dir" && npx -y '@apso/cli@^1.4' schema validate --local) >"$TMP/val_ok.out" 2>"$TMP/val_ok.err"
  ok_rc=$?
  [ "$ok_rc" -eq 0 ] || { fail 55.8 "schema validate exited $ok_rc on valid fixture: $(cat "$TMP/val_ok.out" "$TMP/val_ok.err")"; return; }

  (cd "$invalid_dir" && npx -y '@apso/cli@^1.4' schema validate --local) >"$TMP/val_bad.out" 2>"$TMP/val_bad.err"
  bad_rc=$?
  [ "$bad_rc" -ne 0 ] || { fail 55.8 "schema validate exited 0 on invalid fixture"; return; }

  npx -y '@apso/cli@^1.4' test access --help >"$TMP/ta.out" 2>"$TMP/ta.err"
  ta_rc=$?
  [ "$ta_rc" -eq 0 ] || { fail 55.8 "test access --help exited $ta_rc: $(cat "$TMP/ta.out" "$TMP/ta.err")"; return; }

  mcp_err=$(python3 -c '
import json, select, subprocess, time
proc = subprocess.Popen(
    ["npx", "-y", "@apso/cli@^1.4", "mcp", "serve"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    text=True,
    bufsize=1,
)
def send(msg):
    assert proc.stdin is not None
    proc.stdin.write(json.dumps(msg) + "\n")
    proc.stdin.flush()
def wait_id(target_id, timeout=30.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        remaining = max(0.1, deadline - time.monotonic())
        ready, _, _ = select.select([proc.stdout], [], [], remaining)
        if not ready:
            continue
        line = proc.stdout.readline()
        if not line:
            break
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except Exception:
            continue
        if obj.get("id") == target_id:
            return obj
    return None
try:
    send({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "skills-55-test", "version": "0.1.0"},
        },
    })
    init = wait_id(1)
    if not init or "result" not in init:
        print(f"bad initialize response: {init!r}")
    else:
        send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        send({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
        tools = wait_id(2)
        if not tools or not isinstance(tools.get("result", {}).get("tools"), list) or not tools["result"]["tools"]:
            print(f"bad tools/list response: {tools!r}")
finally:
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)
')
  [ -z "$mcp_err" ] || { fail 55.8 "mcp serve failed: $mcp_err"; return; }
  pass "55.8 Verify npm resolution and published CLI commands for @apso/cli@^1.4"
}

t55_1; t55_2; t55_3; t55_4; t55_5; t55_6; t55_7; t55_8
[ "$fails" -eq 0 ]
