// Checks for features/4.feature. One test per scenario, named by its ID.
// Run from the repo root: node --test features/4.test.mjs
// Each test reads the Step 8 text of the domain-events skill, then the grader
// results of one eval run of domain-events-go-orders and domain-events-orders
// (about $0.32). EVAL_JSON=<report.json> reuses the --json report of a run.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const SKILL = readFileSync(join(ROOT, "plugins/apso/skills/domain-events/SKILL.md"), "utf8");

// Text of a markdown section, from its heading to the next heading of the same
// or higher level. Headings inside code fences do not end the section.
function section(heading) {
  const level = heading.match(/^#+/)[0].length;
  const out = [];
  let on = false;
  let fence = false;
  for (const line of SKILL.split("\n")) {
    if (line.startsWith("```")) fence = !fence;
    if (!on) {
      if (line.startsWith(heading)) on = true;
      else continue;
    } else if (!fence && /^#+ /.test(line) && line.match(/^#+/)[0].length <= level) {
      break;
    }
    out.push(line);
  }
  return out.join("\n");
}

const GO = section("### Step 8: Wire it up (Go)");
const TS = section("### Step 7: Wire it up (TypeScript)");

function assertHas(text, needles, where) {
  for (const s of needles) assert.ok(text.includes(s), `${where} lacks: ${s}`);
}

let report;
let tmp;
before(() => {
  let path = process.env.EVAL_JSON;
  if (!path) {
    tmp = mkdtempSync(join(tmpdir(), "skills4-"));
    path = join(tmp, "report.json");
    execFileSync("claude", ["plugin", "eval", "plugins/apso", "--case", "domain-events-*orders", "--runs", "1",
      "--ablation", "none", "--trust-plugin", "--allow-tools", "Write", "--no-publish", "--threshold", "0",
      "-j", "2", "--json", path], { cwd: ROOT, stdio: "ignore" });
  }
  report = JSON.parse(readFileSync(path, "utf8"));
});
after(() => { if (tmp) rmSync(tmp, { recursive: true, force: true }); });

// Assert that every grader of case `name` whose name starts with `prefix` passed.
function assertGraders(name, prefix) {
  const kase = report.cases.find((c) => c.name === name);
  assert.ok(kase, `eval report has no case ${name}`);
  const graders = kase.arms.with[0].graders.filter((g) => g.name.startsWith(prefix));
  assert.ok(graders.length, `eval report has no graders ${prefix} in ${name}`);
  const bad = graders.filter((g) => !g.passed).map((g) => `${g.name}: ${g.explanation}`);
  assert.deepEqual(bad, [], "eval graders failed");
}

test("[4.1] Wire a Go service with go/domainevents and the generated EventEmittingModels manifest", () => {
  assert.ok(GO, "no Step 8: Wire it up (Go) section");
  assertHas(GO, ["go get github.com/apsoai/apso-packages/go/domainevents@v0.1.0", "domainevents.Register(db",
    "events.EventEmittingModels", "autogen/events/event_emitting_entities.go", "Go 1.24", "v1.31.1"], "Step 8");
  assertGraders("domain-events-go-orders", "4.1");
});

test("[4.2] Configure delivery for a Go service with EVENTS_DESTINATION and stop the poller with handle.Stop()", () => {
  assertHas(GO, ["EVENTS_DESTINATION", "EVENTS_WEBHOOK_URL", "handle.Stop()", "log.Fatal", "SIGTERM"], "Step 8");
  assertGraders("domain-events-go-orders", "4.2");
});

test("[4.3] Do not write a hand-made outbox struct, model hook or relay for a Go service", () => {
  assert.doesNotMatch(GO, /func \([^)]*\) After(Create|Update|Delete|Save)\(/, "Step 8 shows a hand-made hook");
  assert.doesNotMatch(GO, /type \w*(Outbox|DomainEvent)\w* struct/, "Step 8 shows an outbox struct");
  assert.doesNotMatch(GO, /Callback\(\)\.(Create|Update|Delete)\(\)/, "Step 8 shows a callback registration");
  assertHas(GO, ["Never reimplement the engine"], "Step 8");
  assertGraders("domain-events-go-orders", "4.3");
});

test("[4.4] State which Go write paths emit no event or a partial event", () => {
  assertHas(GO, ["`Exec`", "`Raw`", "Session{SkipHooks: true}", "Model(&Order{}).Where(", "Updates("], "Step 8");
  assertGraders("domain-events-go-orders", "4.4");
});

test("[4.5] State that Go compiles the Kafka and AWS SDK dependencies into each binary", () => {
  assertHas(GO, ["segmentio/kafka-go", "AWS SDK", "every binary"], "Step 8");
  assertGraders("domain-events-go-orders", "4.5");
});

test("[4.6] Keep the TypeScript steps for a TypeScript service", () => {
  assertHas(TS, ["npm install @apso/domain-events@^0.1.0",
    "DomainEventsModule.forRoot({ entities: EVENT_EMITTING_ENTITIES })"], "Step 7");
  assertGraders("domain-events-orders", "");
});

test("[4.7] Write opted-in Go entities and semantic events inside db.Transaction", () => {
  assertHas(GO, ["db.Transaction(func(tx *gorm.DB) error", "tx.Create(&domainevents.DomainEvent{", "dedupe"], "Step 8");
  assertGraders("domain-events-go-orders", "4.7");
});
