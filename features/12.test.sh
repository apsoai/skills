#!/bin/sh
# Checks for features/12.feature. One check per scenario, named by its ID.
# Run from the repo root: sh features/12.test.sh [12.<k> ...]
# features/test_12.py runs each scenario as one unittest case.
# Set SKIP_12_9=1 to skip the LLM eval in 12.9.
cd "$(dirname "$0")/.." || exit 1
fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
skip() { echo "SKIP $1: $2"; }
SKILL=plugins/apso/skills/custom-endpoints/SKILL.md
REF=plugins/apso/references/architecture/layer-naming.md

# py: run the Python check on stdin after the helpers below. The check
# appends to problems; the output is empty on success.
py() {
  python3 -c "
import os, pathlib, re, sys
SKILL = pathlib.Path('$SKILL')
REF = pathlib.Path('$REF')
text = SKILL.read_text(encoding='utf-8') if SKILL.exists() else ''
def section(src, title):
    m = re.search(r'^' + re.escape(title) + r'[ \t]*\$', src, re.M)
    if not m:
        return None
    rest = src[m.end():]
    n = re.search(r'^## ', rest, re.M)
    return rest[: n.start()] if n else rest
def row(sec, name):
    return [l for l in sec.splitlines() if l.startswith('| ' + name + ' |')]
problems = []
$(cat)
print('; '.join(problems))
"
}

t12_1() {
  err=$(py <<'EOF'
sec = section(text, '## Layers and Naming')
if sec is None:
    problems.append('section ## Layers and Naming missing')
else:
    hdr = [l for l in sec.splitlines() if l.startswith('| Layer')]
    cols = [c.strip() for c in hdr[0].strip().strip('|').split('|')] if hdr else []
    if cols != ['Layer', 'What lives here', 'How to name it', 'Litmus test']:
        problems.append(f'table header is {cols!r}')
    for name in ('\x60autogen/\x60', '\x60domain/\x60', '\x60extensions/\x60'):
        if len(row(sec, name)) != 1:
            problems.append(f'{name} has {len(row(sec, name))} rows, want 1')
    a = ''.join(row(sec, '\x60autogen/\x60'))
    if not ('.apsorc' in a and re.search(r'regenerated', a, re.I) and re.search(r'never edit\w* by hand', a, re.I)):
        problems.append('autogen row lacks regenerated from .apsorc and never edited by hand')
    e = ''.join(row(sec, '\x60extensions/\x60')).lower()
    for w in ('controllers', 'modules', 'guards', 'interceptors', 'filters', 'mappers'):
        if w not in e:
            problems.append(f'extensions row lacks {w}')
EOF
)
  [ -z "$err" ] || { fail 12.1 "$err"; return; }
  pass "12.1 The custom-endpoints skill has a layer table for autogen, domain and extensions"
}

t12_2() {
  err=$(py <<'EOF'
sec = section(text, '## Layers and Naming') or ''
if not re.search(r'\x60\*\.service\.ts\x60[^\n]*reserved[^\n]*NestJS \x60@Injectable\(\)\x60 provider', sec):
    problems.append('no sentence reserving *.service.ts for a NestJS @Injectable() provider')
low = sec.lower()
for m in ('generated data service', 'domain service', 'any nestjs provider'):
    if m not in low:
        problems.append(f'meaning missing: {m}')
for s in ('Connector', 'Router', 'Port', 'Policy', 'Gateway'):
    if '\x60' + s + '\x60' not in sec:
        problems.append(f'suffix {s} missing')
if not re.search(r'never[^\n.]*\x60Service\x60', sec):
    problems.append('no rule that domain/ files never use the Service suffix')
if not re.search(r'except[^\n.]*cross-entity domain service', sec):
    problems.append('the never-Service rule does not name the cross-entity exception')
if not re.search(r'\x60PaymentConnector\x60[^\n]*not \x60PaymentService\x60', sec):
    problems.append('no PaymentConnector, not PaymentService example')
EOF
)
  [ -z "$err" ] || { fail 12.2 "$err"; return; }
  pass "12.2 The skill reserves service for the NestJS provider sense"
}

t12_3() {
  err=$(py <<'EOF'
sec = section(text, '## Layers and Naming') or ''
d = ''.join(row(sec, '\x60domain/\x60'))
checks = {
    'imports nothing from @nestjs/*': r'[Ii]mports nothing from \x60@nestjs/\*\x60',
    'no request or response object': r'no request or response object',
    'port is an interface': r'port[^|]*interface',
    'concrete adapter lives in extensions/': r'concrete adapter[^|]*\x60extensions/\x60',
    'litmus could this run without Nest/HTTP?': r'[Cc]ould this run without Nest/HTTP\?',
    'code that needs Nest or HTTP goes in extensions/': r'needs Nest or HTTP[^|]*\x60extensions/\x60',
}
for k, p in checks.items():
    if not re.search(p, d):
        problems.append(f'domain row lacks: {k}')
EOF
)
  [ -z "$err" ] || { fail 12.3 "$err"; return; }
  pass "12.3 The skill forbids framework imports in the domain layer"
}

t12_4() {
  err=$(py <<'EOF'
sec = section(text, '## Layers and Naming') or ''
checks = {
    'cross-entity domain service allowed with Service suffix': r'cross-entity domain service[^\n]*\x60domain/\x60[^\n]*\x60Service\x60',
    'CheckoutService in src/domain/checkout.service.ts': r'\x60CheckoutService\x60 in \x60src/domain/checkout\.service\.ts\x60',
    'path domain/ tells it apart from a generated data service': r'path \x60domain/\x60[^\n.]*generated data service',
    'prefer a role name when one is clearer': r'[Pp]refer a role name when one is clearer',
}
for k, p in checks.items():
    if not re.search(p, sec):
        problems.append(f'missing: {k}')
EOF
)
  [ -z "$err" ] || { fail 12.4 "$err"; return; }
  pass "12.4 The skill states the allowed cross-entity domain service exception"
}

t12_5() {
  err=$(py <<'EOF'
if not REF.exists():
    problems.append(f'{REF} missing')
else:
    ref = REF.read_text(encoding='utf-8')
    for name in ('\x60autogen/\x60', '\x60domain/\x60', '\x60extensions/\x60'):
        if len(row(ref, name)) != 1:
            problems.append(f'reference has {len(row(ref, name))} {name} rows, want 1')
    for s in ('Connector', 'Router', 'Port', 'Policy', 'Gateway', 'could this run without Nest/HTTP?', '@nestjs/*', 'CheckoutService', 'PaymentConnector'):
        if s.lower() not in ref.lower():
            problems.append(f'reference lacks {s}')
    if not re.search(r'^## Why the generator[^\n]*\*\.service\.ts', ref, re.M):
        problems.append('reference lacks a section on why the generator forces *.service.ts')
link = '](../../references/architecture/layer-naming.md)'
if link not in text:
    problems.append('skill does not link ../../references/architecture/layer-naming.md')
elif not (SKILL.parent / '../../references/architecture/layer-naming.md').resolve().is_file():
    problems.append('linked path does not resolve to a file')
EOF
)
  [ -z "$err" ] || { fail 12.5 "$err"; return; }
  pass "12.5 An architecture reference defines the layers and the skill links to it"
}

t12_6() {
  err=$(py <<'EOF'
FENCE = '\x60\x60\x60'
def blocks(src):
    return re.findall(FENCE + r'[^\n]*\n(.*?)' + FENCE, src, re.S)
sec = section(text, '## Extension Structure')
if sec is None:
    problems.append('section ## Extension Structure missing')
else:
    tree = next((b for b in blocks(sec) if 'src/domain/' in b), None)
    if tree is None:
        problems.append('no tree with src/domain/')
    else:
        lines = tree.splitlines()
        roots = [l.split()[0] for l in lines if l.startswith('src/')]
        for r in ('src/autogen/', 'src/domain/', 'src/extensions/'):
            if r not in roots:
                problems.append(f'tree lacks root {r}')
        i = next(k for k, l in enumerate(lines) if l.startswith('src/domain/'))
        under = []
        for l in lines[i + 1:]:
            if l.startswith('src/'):
                break
            under.append(l.split('\u2190')[0].strip())
        if not any(re.search(r'\.(connector|router|port|policy|gateway)\.ts$', u) for u in under):
            problems.append('no role-named port file under src/domain/')
        bad = [u for u in under if u.endswith('.service.ts')]
        if bad:
            problems.append(f'service files under src/domain/: {bad}')
for b in blocks(text):
    first = b.lstrip().splitlines()[0] if b.strip() else ''
    if first.startswith('// src/domain/') and '@nestjs/' in b:
        problems.append(f'code block {first} imports @nestjs/')
EOF
)
  [ -z "$err" ] || { fail 12.6 "$err"; return; }
  pass "12.6 No example in the skill puts a Service file or a Nest import in domain/"
}

t12_7() {
  err=$(py <<'EOF'
m = re.match(r'---\n(.*?)\n---\n', text, re.S)
fm = m.group(1) if m else ''
lines = fm.splitlines()
if 'name: custom-endpoints' not in lines:
    problems.append('frontmatter lacks name: custom-endpoints')
if 'category: api' not in lines:
    problems.append('frontmatter lacks category: api')
desc = next((l for l in lines if l.startswith('description:')), '')
for p in ('layer naming', 'domain layer', 'where does this code go'):
    if p not in desc:
        problems.append(f'description lacks {p!r}')
EOF
)
  [ -z "$err" ] || { fail 12.7 "$err"; return; }
  pass "12.7 The skill description triggers on layer and naming questions"
}

t12_8() {
  for f in plugins/apso/.claude-plugin/plugin.json plugins/apso/.cursor-plugin/plugin.json plugins/apso/package.json .claude-plugin/marketplace.json; do
    python3 -m json.tool "$f" >/dev/null 2>&1 || { fail 12.8 "$f is not valid JSON"; return; }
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
elif tuple(int(part) for part in versions[0].split(".")) < (0, 10, 0):
    print("version " + versions[0] + " is below 0.10.0")
')
  [ -z "$err" ] || { fail 12.8 "$err"; return; }
  pass "12.8 The plugin version is higher than before and the same in every manifest"
}

t12_9() {
  if [ -n "$SKIP_12_9" ]; then skip 12.9 "SKIP_12_9 is set"; return; fi
  command -v claude >/dev/null 2>&1 || { skip 12.9 "claude CLI unavailable"; return; }
  log=$(mktemp "${TMPDIR:-/tmp}/eval12.XXXXXX") || { fail 12.9 "mktemp failed"; return; }
  # Run the eval in its own session: claude can signal its process group,
  # which would stop this script too.
  CLAUDECODE=1 python3 -c '
import subprocess, sys
with open(sys.argv[1], "w") as out:
    p = subprocess.run(["sh", "scripts/pre-commit-evals.sh", "custom-endpoints-override"], stdout=out, stderr=subprocess.STDOUT, start_new_session=True)
sys.exit(p.returncode)
' "$log"
  rc=$?
  if [ "$rc" -ne 0 ]; then
    fail 12.9 "eval exited $rc: $(tail -5 "$log" | tr '\n' ' ')"
    rm -f "$log"
    return
  fi
  rm -f "$log"
  pass "12.9 The custom-endpoints eval still passes"
}

t12_10() {
  err=$(py <<'EOF'
body = re.sub(r'^---\n.*?\n---\n', '', text, count=1, flags=re.S)
cut = body.find('\n## Layers and Naming')
if cut < 0:
    problems.append('section ## Layers and Naming missing')
else:
    pre = body[:cut]
    bad = re.search(r'([Aa]ll custom code|[Cc]ustom code (lives|goes)|[Cc]ustom controllers and services go) in \x60src/extensions/\x60', pre)
    if bad:
        problems.append(f'intro says {bad.group(0)!r}')
    if not re.search(r'Nest adapters[^\n.]*\x60src/extensions/\x60', pre):
        problems.append('intro does not put Nest adapters in src/extensions/')
    if not re.search(r'[Ff]ramework-free business logic and ports[^\n.]*\x60src/domain/\x60', pre):
        problems.append('intro does not put framework-free business logic and ports in src/domain/')
    if not re.search(r'\x60apso generate\x60 overwrites only \x60autogen/\x60[^\n.]*preserves \x60extensions/\x60 and \x60domain/\x60', pre):
        problems.append('intro lacks: apso generate overwrites only autogen/ and preserves extensions/ and domain/')
EOF
)
  [ -z "$err" ] || { fail 12.10 "$err"; return; }
  pass "12.10 The skill introduction agrees with the three-layer model"
}

# With arguments such as "12.3", run only those scenarios.
if [ "$#" -gt 0 ]; then
  for id in "$@"; do
    case "$id" in
      12.[0-9]|12.10) "t12_${id#12.}" ;;
      *) fail "$id" "unknown scenario ID" ;;
    esac
  done
else
  t12_1; t12_2; t12_3; t12_4; t12_5; t12_6; t12_7; t12_8; t12_9; t12_10
fi
[ "$fails" -eq 0 ]
