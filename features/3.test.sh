#!/bin/sh
# Checks for features/3.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/3.test.sh [3.1 3.2 ...]
# 3.9 and 3.12 install apso-domain-events==0.1.0 from PyPI into a temporary
# virtual environment. If PyPI or uv is not available, they print "skip".
# 3.10 runs the domain-events-orders eval (1 to 2 minutes).
cd "$(dirname "$0")/.." || exit 1
SKILL=plugins/apso/skills/domain-events/SKILL.md
S8="### Step 8: Wire it up (Python)"
S7="### Step 7: Wire it up (TypeScript)"
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
skip() { echo "skip $1: $2"; }
# Text of a markdown section in file $2 (default $SKILL), from its heading to
# the next heading of the same or higher level. Fences may be indented.
section() {
  awk -v h="$1" 'BEGIN { lvl = match(h, /[^#]/) - 1 }
    /^[ ]*```/ { fence = !fence }
    index($0, h) == 1 { on = 1; print; next }
    on && !fence && /^#+ / { if (match($0, /[^#]/) - 1 <= lvl) exit }
    on { print }' "${2:-$SKILL}"
}
has() { printf '%s' "$1" | grep -qF -- "$2"; }
# Line number of the first line in $1 that has the fixed string $2.
line_of() { printf '%s\n' "$1" | grep -nF -- "$2" | head -1 | cut -d: -f1; }
# Python blocks of the Step 8 section, dedented, written to $1/block<N>.py.
extract_py() {
  section "$S8" | python3 -c '
import sys, textwrap
out, blocks, cur = sys.argv[1], [], None
for line in sys.stdin.read().split("\n"):
    s = line.strip()
    if cur is None and s == "```python":
        cur = []
    elif cur is not None and s == "```":
        blocks.append(textwrap.dedent("\n".join(cur)) + "\n"); cur = None
    elif cur is not None:
        cur.append(line)
for i, b in enumerate(blocks):
    open("%s/block%d.py" % (out, i), "w").write(b)
print(len(blocks))' "$1"
}
VENV=""
make_venv() {
  [ -n "$VENV" ] && return 0
  command -v uv >/dev/null 2>&1 || return 1
  VENV=$(mktemp -d)
  uv venv -q --python 3.12 "$VENV/v" >/dev/null 2>&1 &&
    uv pip install -q --python "$VENV/v/bin/python" 'apso-domain-events==0.1.0' >/dev/null 2>&1 ||
    { rm -rf "$VENV"; VENV=""; return 1; }
}

t3_1() {
  v=$(section "$S8")
  [ -n "$v" ] || { fail 3.1 "no section $S8"; return; }
  l7=$(grep -nF -- "$S7" "$SKILL" | cut -d: -f1); l8=$(grep -nF -- "$S8" "$SKILL" | cut -d: -f1)
  [ -n "$l7" ] && [ "$l8" -gt "$l7" ] || { fail 3.1 "Step 8 is not after Step 7"; return; }
  printf '%s\n' "$v" | awk '/^[ ]*```bash/{b=1;next} /^[ ]*```/{b=0} b' | grep -qF "pip install 'apso-domain-events~=0.1.0'" ||
    { fail 3.1 "no bash block with pip install 'apso-domain-events~=0.1.0'"; return; }
  for s in "[kafka]" "[aws]" "[fastapi]" '"apso-domain-events~=0.1.0"' '"psycopg[binary]"' "dependencies" "pyproject.toml"; do
    has "$v" "$s" || { fail 3.1 "missing: $s"; return; }
  done
  pass "3.1 Step 8 installs apso-domain-events and names extras and pyproject dependencies"
}
t3_2() {
  v=$(section "$S8")
  for s in "register_domain_events(" "entities=EVENT_EMITTING_ENTITIES" "from app.autogen.events.event_emitting_entities import EVENT_EMITTING_ENTITIES" \
    "apso generate" "app/autogen/events/event_emitting_entities.py" ".apsorc" "emitEvents" "apso_domain_events.Base.metadata" \
    "target_metadata" "alembic revision --autogenerate" "alembic upgrade head" "must exist before the relay starts"; do
    has "$v" "$s" || { fail 3.2 "missing: $s"; return; }
  done
  pass "3.2 Step 8 calls register_domain_events with the manifest and creates the events table"
}
t3_3() {
  v=$(section "$S8")
  for s in 'sync `Session`' '`Engine`' '`sessionmaker`' '`AsyncEngine`' 'DATABASE_URL.replace("+asyncpg", "+psycopg")' \
    "events.relay.start()" "await events.relay.stop()" "lifespan" 'does not call `app=`'; do
    has "$v" "$s" || { fail 3.3 "missing: $s"; return; }
  done
  a=$(line_of "$v" "await events.relay.stop()"); b=$(line_of "$v" "await engine.dispose()")
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || { fail 3.3 "relay.stop() is not before engine.dispose()"; return; }
  pass "3.3 Step 8 gives the relay a sync engine and runs it in the lifespan"
}
t3_4() {
  v=$(section "$S8")
  for s in "Query.update()" "Query.delete()" '`execute()`' "before_flush" "session.execute(update(...))" "session.execute(delete(...))" \
    "through the ORM session" "in the same transaction"; do
    has "$v" "$s" || { fail 3.4 "missing: $s"; return; }
  done
  pass "3.4 Step 8 states the bulk and Core execute bypass"
}
t3_5() {
  v=$(section "$S8")
  [ -n "$v" ] || { fail 3.5 "no section $S8"; return; }
  for s in "__tablename__" "event.listen(" "def process_pending" "class DomainEventRelay"; do
    has "$v" "$s" && { fail 3.5 "contains: $s"; return; }
  done
  pass "3.5 Step 8 has no hand-written outbox model, listener or relay"
}
t3_6() {
  v=$(section "$S8")
  for s in "EVENTS_DESTINATION=webhook" "EVENTS_WEBHOOK_URL" "EVENTS_WEBHOOK_SECRET" "(DefaultDomainEventMapper)" "mapper=" \
    "session.add(DomainEvent(" "app/extensions/" "commit inside"; do
    has "$v" "$s" || { fail 3.6 "missing: $s"; return; }
  done
  a=$(line_of "$v" 'order.status = "fulfilled"'); b=$(line_of "$v" "session.add(DomainEvent("); c=$(line_of "$v" "await session.commit()")
  [ -n "$a" ] && [ -n "$b" ] && [ -n "$c" ] && [ "$a" -lt "$c" ] && [ "$b" -lt "$c" ] || { fail 3.6 "state change and event are not before one commit()"; return; }
  n=$(printf '%s\n' "$v" | grep -cF "session.commit()")
  [ "$n" -eq 1 ] || { fail 3.6 "expected one session.commit() in the section, found $n"; return; }
  pass "3.6 Step 8 configures delivery, the mapper and a same-transaction semantic event"
}
t3_7() {
  base=$(mktemp); git show origin/main:"$SKILL" > "$base" 2>/dev/null || { fail 3.7 "cannot read origin/main:$SKILL"; rm -f "$base"; return; }
  [ "$(section "$S7")" = "$(section "$S7" "$base")" ] || { fail 3.7 "Step 7 differs from origin/main"; rm -f "$base"; return; }
  rm -f "$base"
  pass "3.7 Step 7 is the same as on origin/main"
}
t3_8() {
  r=$(section "## Related Work" | grep -F "Python / SQLAlchemy")
  has "$r" "apso-domain-events" || { fail 3.8 "Related Work Python entry lacks apso-domain-events"; return; }
  has "$r" "Step 8" || { fail 3.8 "Related Work Python entry does not point to Step 8"; return; }
  intro=$(awk '/^## /{exit} {print}' "$SKILL")
  has "$intro" "Step 8" || { fail 3.8 "intro does not point Python readers to Step 8"; return; }
  pass "3.8 Related Work and the intro point Python readers to Step 8"
}
t3_9() {
  make_venv || { skip 3.9 "PyPI or uv not reachable"; return; }
  d=$(mktemp -d); n=$(extract_py "$d")
  [ "$n" -gt 0 ] || { fail 3.9 "no python blocks"; rm -rf "$d"; return; }
  for f in "$d"/block*.py; do
    "$VENV/v/bin/python" -m py_compile "$f" || { fail 3.9 "$(basename "$f") does not compile"; rm -rf "$d"; return; }
  done
  out=$("$VENV/v/bin/python" -c '
import ast, sys, glob, apso_domain_events as m
bad = []
for f in sorted(glob.glob(sys.argv[1] + "/block*.py")):
    for node in ast.walk(ast.parse(open(f).read())):
        if isinstance(node, ast.ImportFrom) and node.module == "apso_domain_events":
            bad += [a.name for a in node.names if not hasattr(m, a.name)]
print(" ".join(bad))' "$d")
  rm -rf "$d"
  [ -z "$out" ] || { fail 3.9 "names not exported: $out"; return; }
  pass "3.9 Step 8 python blocks ($n) compile and import real names"
}
t3_10() {
  sh scripts/pre-commit-evals.sh domain-events-orders || { fail 3.10 "eval domain-events-orders failed"; return; }
  pass "3.10 the domain-events-orders eval passes"
}
t3_11() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null || { fail 3.11 "$f is not valid JSON"; return; }
  done
  out=$(python3 -c 'import json
p=[json.load(open(f))["version"] for f in ("plugins/apso/.claude-plugin/plugin.json","plugins/apso/.cursor-plugin/plugin.json","plugins/apso/package.json")]
p+=[x["version"] for x in json.load(open(".claude-plugin/marketplace.json"))["plugins"] if x["name"]=="apso"]
v=[tuple(int(n) for n in s.split(".")) for s in p]
ok=len(p)==4 and len(set(p))==1 and len(v[0])==3 and v[0]>(0,9,2)
print(("ok " if ok else "bad ")+" ".join(p))')
  case "$out" in ok*) ;; *) fail 3.11 "versions: $out"; return ;; esac
  pass "3.11 plugin version is the same in every manifest and higher than 0.9.2 (${out#ok })"
}
t3_12() {
  make_venv || { skip 3.12 "PyPI or uv not reachable"; return; }
  d=$(mktemp -d); extract_py "$d" >/dev/null
  m=$(grep -lF "(DefaultDomainEventMapper)" "$d"/block*.py | head -1)
  [ -n "$m" ] || { fail 3.12 "no mapper subclass block"; rm -rf "$d"; return; }
  out=$("$VENV/v/bin/python" - "$m" <<'PY' 2>&1
import sys, uuid
from sqlalchemy import create_engine, String, select
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, Session
from apso_domain_events import (Base as EventsBase, DefaultDomainEventMapper, DomainEvent,
                                register_domain_events, unregister_capture)

# Load the mapper subclass exactly as the section writes it.
ns = {}
exec(open(sys.argv[1]).read(), ns)
mapper_cls = next(v for v in ns.values() if isinstance(v, type)
                  and issubclass(v, DefaultDomainEventMapper) and v is not DefaultDomainEventMapper)


class B(DeclarativeBase):
    pass


class Order(B):
    __tablename__ = "orders"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    status: Mapped[str] = mapped_column(String(32))


class Dest:
    name = "test"

    def __init__(self):
        self.sent = []

    def deliver(self, evt):
        self.sent.append((evt.type, evt.payload))


engine = create_engine("sqlite://")
B.metadata.create_all(engine)
EventsBase.metadata.create_all(engine)
dest = Dest()
events = register_domain_events(engine, entities=[Order], mapper=mapper_cls(), destinations=[dest])
try:
    oid = str(uuid.uuid4())
    with Session(engine) as s:
        s.add(Order(id=oid, status="new"))
        s.commit()
    with Session(engine) as s:
        rows = s.execute(select(DomainEvent)).scalars().all()
        assert [(r.type, r.status) for r in rows] == [("order.created", "pending")], rows
    with Session(engine) as s:
        s.add(Order(id=str(uuid.uuid4()), status="new"))
        s.flush()
        s.rollback()
    with Session(engine) as s:
        assert len(s.execute(select(DomainEvent)).scalars().all()) == 1
    assert events.relay.process_pending() == 1
    with Session(engine) as s:
        assert s.execute(select(DomainEvent.status)).scalars().all() == ["published"]
    assert [t for t, _ in dest.sent] == ["order.created"], dest.sent
    assert dest.sent[0][1].get("id") == oid, dest.sent
finally:
    unregister_capture(events.capture_listener)
print("ok")
PY
)
  rm -rf "$d"
  [ "$out" = ok ] || { fail 3.12 "$out"; return; }
  pass "3.12 documented wiring writes one event in the same transaction and the relay publishes it"
}
t3_13() {
  v=$(section "$S8")
  for s in "one time for each process" "global listener" "to_payload" "before the INSERT" "server default" "uuid.uuid4()"; do
    has "$v" "$s" || { fail 3.13 "missing: $s"; return; }
  done
  pass "3.13 Step 8 states the limits of before_flush capture"
}
if [ $# -gt 0 ]; then for t in "$@"; do "t$(echo "$t" | tr . _)"; done
else t3_1; t3_2; t3_3; t3_4; t3_5; t3_6; t3_7; t3_8; t3_9; t3_10; t3_11; t3_12; t3_13; fi
[ -n "$VENV" ] && rm -rf "$VENV"
[ "$fails" -eq 0 ]
