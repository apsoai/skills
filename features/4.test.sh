#!/bin/sh
# Checks for features/4.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/4.test.sh
# Each check reads the Step 8 text of the domain-events skill, then the grader
# results of one eval run of domain-events-go-orders and domain-events-orders
# (about $0.32). EVAL_JSON=<report.json> reuses the --json report of a run.
cd "$(dirname "$0")/.." || exit 1
SKILL=plugins/apso/skills/domain-events/SKILL.md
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
GO=$(section "### Step 8: Wire it up (Go)")
TS=$(section "### Step 7: Wire it up (TypeScript)")

REPORT=${EVAL_JSON:-}
if [ -z "$REPORT" ]; then
  TMP=$(mktemp -d "${TMPDIR:-/tmp}/skills4.XXXXXX") || exit 1
  trap 'rm -rf "$TMP"' EXIT
  REPORT="$TMP/report.json"
  claude plugin eval plugins/apso --case 'domain-events-*orders' --runs 1 --ablation none \
    --trust-plugin --allow-tools Write --no-publish --threshold 0 -j 2 --json "$REPORT" >"$TMP/eval.log" 2>&1
fi
# Print the graders of case $1 whose names start with $2 and did not pass, or
# "missing" when the case or such a grader is not in the report.
failed_graders() {
  node -e 'const [f, c, p] = process.argv.slice(1);
    let j; try { j = JSON.parse(require("fs").readFileSync(f)); } catch (e) { console.log("missing report"); process.exit(0); }
    const k = j.cases.find((x) => x.name === c); if (!k) { console.log("missing case " + c); process.exit(0); }
    const run = k.arms.with[0]; const gs = run.graders.filter((g) => g.name.startsWith(p));
    if (!gs.length) console.log("missing graders " + p);
    for (const g of gs) if (!g.passed) console.log(g.name + ": " + g.explanation);' "$REPORT" "$1" "$2"
}
graders_pass() {
  bad=$(failed_graders "$1" "$2")
  [ -z "$bad" ] || { fail "$3" "eval: $bad"; return 1; }
}

t4_1() {
  [ -n "$GO" ] || { fail 4.1 "no Step 8: Wire it up (Go) section"; return; }
  for s in "go get github.com/apsoai/apso-packages/go/domainevents@v0.1.0" "domainevents.Register(db" "events.EventEmittingModels" "autogen/events/event_emitting_entities.go" "Go 1.24" "v1.31.1"; do
    has "$GO" "$s" || { fail 4.1 "Step 8 lacks: $s"; return; }
  done
  graders_pass domain-events-go-orders 4.1 4.1 || return
  pass "4.1 wire a Go service with go/domainevents and EventEmittingModels"
}
t4_2() {
  for s in EVENTS_DESTINATION EVENTS_WEBHOOK_URL "handle.Stop()" "log.Fatal" "SIGTERM"; do
    has "$GO" "$s" || { fail 4.2 "Step 8 lacks: $s"; return; }
  done
  graders_pass domain-events-go-orders 4.2 4.2 || return
  pass "4.2 EVENTS_DESTINATION delivery and handle.Stop()"
}
t4_3() {
  printf '%s' "$GO" | grep -qE 'func \([^)]*\) After(Create|Update|Delete|Save)\(' && { fail 4.3 "Step 8 shows a hand-made hook"; return; }
  printf '%s' "$GO" | grep -qE 'type [A-Za-z0-9_]*(Outbox|DomainEvent)[A-Za-z0-9_]* struct' && { fail 4.3 "Step 8 shows an outbox struct"; return; }
  printf '%s' "$GO" | grep -qE 'Callback\(\)\.(Create|Update|Delete)\(\)' && { fail 4.3 "Step 8 shows a callback registration"; return; }
  has "$GO" "Never reimplement the engine" || { fail 4.3 "Step 8 does not forbid hand-made engine code"; return; }
  graders_pass domain-events-go-orders 4.3 4.3 || return
  pass "4.3 no hand-made outbox struct, hook or relay for Go"
}
t4_4() {
  for s in "\`Exec\`" "\`Raw\`" "Session{SkipHooks: true}" "Model(&Order{}).Where(" "Updates("; do
    has "$GO" "$s" || { fail 4.4 "Step 8 lacks: $s"; return; }
  done
  graders_pass domain-events-go-orders 4.4 4.4 || return
  pass "4.4 Go write paths that emit no event or a partial event"
}
t4_5() {
  for s in "segmentio/kafka-go" "AWS SDK" "every binary"; do
    has "$GO" "$s" || { fail 4.5 "Step 8 lacks: $s"; return; }
  done
  graders_pass domain-events-go-orders 4.5 4.5 || return
  pass "4.5 Kafka and AWS SDK packages are in every Go binary"
}
t4_6() {
  for s in "npm install @apso/domain-events@^0.1.0" "DomainEventsModule.forRoot({ entities: EVENT_EMITTING_ENTITIES })"; do
    has "$TS" "$s" || { fail 4.6 "Step 7 lacks: $s"; return; }
  done
  graders_pass domain-events-orders "" 4.6 || return
  pass "4.6 TypeScript steps kept for a TypeScript service"
}
t4_7() {
  for s in "db.Transaction(func(tx *gorm.DB) error" "tx.Create(&domainevents.DomainEvent{" "dedupe"; do
    has "$GO" "$s" || { fail 4.7 "Step 8 lacks: $s"; return; }
  done
  graders_pass domain-events-go-orders 4.7 4.7 || return
  pass "4.7 opted-in writes and semantic events inside db.Transaction"
}
t4_1; t4_2; t4_3; t4_4; t4_5; t4_6; t4_7
[ "$fails" -eq 0 ]
