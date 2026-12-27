// Checks for features/17.feature. One test per scenario, named by its ID.
// Run from the repo root: node --test features/17.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  readlinkSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const MT_PATH = join(ROOT, "plugins/apso/skills/multi-tenancy/SKILL.md");
const CE_PATH = join(ROOT, "plugins/apso/skills/custom-endpoints/SKILL.md");
const REF_PATH = join(ROOT, "plugins/apso/references/tenant-scoping.md");
const CUSTOM_ROUTE_CTRL = "src/extensions/ProjectReport/ProjectReport.controller.ts";
const REPORT_QUERY_SVC = "src/extensions/InvoiceReport/InvoiceReport.service.ts";

const readText = (p) => readFileSync(p, "utf8");

function section(doc, heading) {
  const level = heading.match(/^#+/)[0].length;
  const out = [];
  let on = false;
  let fence = false;
  for (const line of doc.split("\n")) {
    if (line.startsWith("```")) fence = !fence;
    if (!on) {
      if (line.trim() === heading) on = true;
      else continue;
    } else if (!fence && /^#+ /.test(line) && line.match(/^#+/)[0].length <= level) {
      break;
    }
    out.push(line);
  }
  return out.join("\n");
}

function frontmatter(doc) {
  const m = doc.match(/^---\n([\s\S]*?)\n---/);
  return m ? m[1] : "";
}

function assertIncludesAll(text, needles, label) {
  for (const needle of needles) {
    assert.ok(text.includes(needle), `${label} missing: ${needle}`);
  }
}

function semverGt(a, b) {
  const pa = a.split(".").map(Number);
  const pb = b.split(".").map(Number);
  for (let i = 0; i < 3; i++) {
    if (pa[i] !== pb[i]) return pa[i] > pb[i];
  }
  return false;
}

function parseYaml(yamlText) {
  const raw = execFileSync(
    "python3",
    [
      "-c",
      "import json, sys, yaml; print(json.dumps(yaml.safe_load(sys.stdin.read())))",
    ],
    { input: yamlText, encoding: "utf8" },
  );
  return JSON.parse(raw);
}

function parseGrader(filePath) {
  const raw = readText(filePath);
  const m = raw.match(/^---\n([\s\S]*?)\n---\n?([\s\S]*)$/);
  assert.ok(m, `${filePath} must have YAML frontmatter`);
  const parsed = parseYaml(m[1]);
  assert.equal(typeof parsed, "object", `${filePath} frontmatter must parse as a YAML object`);
  assert.ok(parsed !== null, `${filePath} frontmatter must not be null`);
  return { meta: m[1], data: parsed, body: m[2] };
}

function loadGraders(evalDir) {
  const gdir = join(evalDir, "graders");
  assert.ok(existsSync(gdir), `${gdir} must exist`);
  return readdirSync(gdir)
    .filter((f) => f.endsWith(".md"))
    .sort()
    .map((f) => ({ name: f, path: join(gdir, f), ...parseGrader(join(gdir, f)) }));
}

function stripCodeFences(text) {
  return text.replace(/```[\s\S]*?```/g, "");
}

function assertRegexGradersCompile(graders, evalName) {
  const regexGraders = graders.filter((g) => g.data.type === "regex");
  assert.ok(regexGraders.length > 0, `${evalName} must define at least one regex grader`);
  for (const g of regexGraders) {
    assert.equal(typeof g.data.pattern, "string", `${evalName}/${g.name} pattern must be a string`);
    assert.doesNotThrow(
      () => new RegExp(g.data.pattern),
      `${evalName}/${g.name} pattern failed to compile in JS RegExp: ${g.data.pattern}`,
    );
  }
}

function evalNotContainsGrader(grader, files, prProse) {
  assert.equal(grader.data.type, "regex");
  assert.equal(grader.data.match, "not_contains");
  assert.equal(grader.data.target?.source, "file");
  const targetPath = grader.data.target?.path;
  assert.equal(typeof targetPath, "string");
  const content = Object.prototype.hasOwnProperty.call(files, targetPath) ? files[targetPath] : "";
  const re = new RegExp(grader.data.pattern);
  // Confirm PR prose is never scanned when target.source === "file".
  assert.equal(typeof prProse, "string");
  return !re.test(content);
}

test("[17.1] Document @Scoped and @ScopeWhere for custom routes in multi-tenancy", () => {
  const full = readText(MT_PATH);
  assert.equal(
    full.split("## Scoping Custom Routes and Extension Queries").length - 1,
    1,
    "scoping guidance must have one canonical section",
  );
  const sec = section(full, "## Scoping Custom Routes and Extension Queries");
  assert.ok(sec, "multi-tenancy/SKILL.md lacks ## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    [
      "@apso/cli",
      "2.0.0",
      "@Scoped('<Entity>')",
      "{ key: { param: 'col' } }",
      "@ScopeWhere()",
      "<Entity>ScopedRepository",
      "500",
      "403",
      'scoped("<Entity>")',
      "ScopedQuery",
      "handlers.Scoped",
      "services.New<Entity>ScopedRepository",
    ],
    "multi-tenancy scoping section",
  );
  assert.match(sec, /tenant scope only/i);
  assert.match(sec, /entity permissions?|@Permission/i);
  assert.match(sec, /relation loads?|relations/i);
  assert.match(
    sec,
    /every query[^.\n]*either[^.\n]*<Entity>ScopedRepository[^.\n]*@ScopeWhere\(\)/i,
    "must require every handler query to use either <Entity>ScopedRepository or @ScopeWhere()",
  );
  assert.match(
    sec,
    /only need[^.\n]*@ScopeWhere\(\)[^.\n]*raw repository or raw SQL/i,
    "must limit @ScopeWhere() requirement to raw repository or raw SQL queries",
  );
  assert.doesNotMatch(
    sec,
    /pass[^.\n]*@ScopeWhere\(\)[^.\n]*into every TypeORM query/i,
    "must not require @ScopeWhere() on every TypeORM query when ScopedRepository is used",
  );
  assert.match(sec, /reads by key|single-row reads?/i);
  assert.match(sec, /@ScopeWhere\(\)[^.\n]*without\s+`@Scoped`|without\s+`@Scoped`[^.\n]*500/i);
  assert.match(sec, /missing key param|does not name the key/i);
  assert.match(sec, /unknown or unscoped entity|not a tenant-scoped entity/i);
  assert.match(sec, /class definition time|when the controller class is defined/i);
  assert.match(sec, new RegExp("(never|do not|don't|forbid)[^\\n]*tenant ID[^\\n]*(body|query)", "i"));
});

test("[17.2] Document ScopedRepository for extension queries in multi-tenancy", () => {
  const sec = section(readText(MT_PATH), "## Scoping Custom Routes and Extension Queries");
  assert.ok(sec, "multi-tenancy/SKILL.md lacks ## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    [
      "Repository<T>",
      "src/extensions/",
      "<Entity>ScopedRepository",
      "autogen/guards",
      "GuardsModule",
      '"guards": false',
      "find",
      "findOne",
      "count",
      "save",
      "update",
      "delete",
      "Update",
      "Delete",
      "CheckScope",
      "create()",
      "query()",
      "createQueryBuilder()",
      "ForbiddenException",
      "403",
      "cache",
      "id",
      "400",
      "relations",
      "x-api-key",
      "scopeOptions.bypassRoles",
      "2.0.0",
    ],
    "multi-tenancy ScopedRepository docs",
  );
  assert.match(sec, /append-only/i);
  assert.match(sec, /Update[^.\n]*Delete[^.\n]*omitted|omitted[^.\n]*append-only|only when the entity is not append-only/i);
  assert.match(sec, /does \*\*not\*\* expose|does not expose/i);
  assert.match(sec, /outside a request context|no request context/i);
  assert.match(
    sec,
    /ordinary authenticated caller without a tenant[^\n]*x-api-key[^\n]*scopeOptions\.bypassRoles[^\n]*ForbiddenException/i,
    "must describe ordinary authenticated caller without tenant/service identity/bypassRoles getting ForbiddenException",
  );
  assert.match(sec, /root entity only/i);
  assert.match(sec, /skip tenant checks/i);
  assert.match(sec, /succeed without a tenant inside a request context/i);
  assert.match(sec, /SERIALIZABLE/);
});

test("[17.3] Allow .unscoped() only for intentional cross-tenant code with PR disclosure", () => {
  const sec = section(readText(MT_PATH), "## Scoping Custom Routes and Extension Queries");
  assert.ok(sec, "multi-tenancy/SKILL.md lacks ## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    [
      ".unscoped()",
      "Repository<T>",
      "UnscopedQuery",
      "select",
      "all",
      "get",
      "count",
      ".Unscoped(ctx)",
      "*gorm.DB",
      "No request context",
      "403",
    ],
    "multi-tenancy unscoped docs",
  );
  assert.match(sec, /read-only/i);
  assert.match(sec, /no argument|takes no argument/i);
  assert.match(sec, /background job/i);
  assert.match(sec, /global audit/i);
  assert.match(sec, /catch(ing)?\s+(a\s+)?403|retry(ing)?\s+unscoped/i);
  assert.match(sec, /cross-tenant permission/i);
  assert.match(sec, /pull request description|PR description/i);
  assert.match(sec, /no tenant (or|and) (entity )?permission check/i);
});

test("[17.4] Explain how to test cross-tenant isolation in multi-tenancy", () => {
  const sec = section(readText(MT_PATH), "## Scoping Custom Routes and Extension Queries");
  assert.ok(sec, "multi-tenancy/SKILL.md lacks ## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    ["workspace A", "workspace B", "bypassRoles", "403", "services.ErrForbidden", "apso test access"],
    "multi-tenancy testing checklist",
  );
  assert.match(sec, /seed/i);
  assert.match(sec, /exact/i);
  assert.match(sec, /denied or excluded|excluded or denied/i);
  assert.match(sec, /write(s| rows)?/i);
  assert.match(sec, /authenticated ordinary user with no tenant and no `bypassRoles`/i);
  assert.match(sec, /authorized execution/i);
  assert.match(sec, /unauthorized rejection/i);
  assert.match(sec, /local database/i);
});

test("[17.5] Align custom-endpoints and multi-tenancy metadata with scoped extension rules", () => {
  const ce = readText(CE_PATH);
  const mt = readText(MT_PATH);

  assert.equal(
    ce.split("## Tenant Scoping in Extensions").length - 1,
    1,
    "extension guidance must have one canonical section",
  );
  const tenantSec = section(ce, "## Tenant Scoping in Extensions");
  assert.ok(tenantSec, "custom-endpoints/SKILL.md lacks ## Tenant Scoping in Extensions");
  assertIncludesAll(
    tenantSec,
    [
      "multi-tenancy",
      "@Scoped",
      "@ScopeWhere",
      "<Entity>ScopedRepository",
      ".unscoped()",
      "create()",
      "query()",
      "createQueryBuilder()",
      "2.0.0",
      "workspace A",
      "workspace B",
    ],
    "custom-endpoints Tenant Scoping in Extensions",
  );
  assert.match(
    stripCodeFences(tenantSec),
    new RegExp("ScopedRepository`?\\s+does\\s+(\\*\\*)?not(\\*\\*)?\\s+expose\\s+`create\\(\\)`,\\s*`query\\(\\)`,\\s*or\\s*`createQueryBuilder\\(\\)`", "i"),
    "Tenant Scoping in Extensions prose must state ScopedRepository does not expose create(), query(), or createQueryBuilder()",
  );
  assert.match(tenantSec, /succe(ss|eds)/i);
  assert.match(tenantSec, /exclud|deni/i);

  for (const heading of [
    "## Pattern 2: Aggregation Endpoint",
    "## Pattern 6: Report Query (hand-written SQL)",
  ]) {
    const p = section(ce, heading);
    assert.ok(p, `missing ${heading}`);
    assert.match(p, /raw SQL exception/i, `${heading} must be labeled as a raw SQL exception`);
    assert.match(p, /\$1/, `${heading} must reference $1 filtering`);
    assert.match(p, /@ScopeWhere\(\)/, `${heading} must reference @ScopeWhere()`);
    assert.match(p, /verified auth context/i, `${heading} must tie filter to verified auth context`);
  }

  const p6 = section(ce, "## Pattern 6: Report Query (hand-written SQL)");
  assertIncludesAll(
    p6,
    [
      "SELECT count(*) FROM task t",
      "SELECT sum(e.hours) FROM time_entry e",
      "subquery",
      "string interpolation",
      "ORDER BY",
      "postgres-performance.md",
    ],
    "Pattern 6 SQL trap rules",
  );

  for (const heading of [
    "## Pattern 1: Custom Action Endpoint",
    "## Pattern 3: Bulk Operations",
    "## Pattern 5: Nested Resource Endpoints",
    "## Pattern 7: Agent-callable action (MCP tool)",
  ]) {
    const p = section(ce, heading);
    assert.ok(p, `missing ${heading}`);
    assert.match(p, /@Scoped/, `${heading} must use @Scoped`);
    assert.match(p, /ScopedRepository/, `${heading} must use <Entity>ScopedRepository`);
  }

  const ceFm = frontmatter(ce);
  assert.match(ceFm, /^name:\s*custom-endpoints$/m);
  assert.match(ceFm, /^category:\s*api$/m);
  assert.ok(section(ce, "## Layers and Naming"), "custom-endpoints must keep ## Layers and Naming");

  const mtFm = frontmatter(mt);
  assertIncludesAll(mtFm, ["@Scoped", "ScopedRepository"], "multi-tenancy frontmatter description");

  const scopeOpts = section(mt, "## Scope Options");
  assertIncludesAll(scopeOpts, ["bypassRoles", "2.0.0", "x-api-key"], "multi-tenancy Scope Options");
  assert.match(scopeOpts, /older.*CLI|before.*2\.0|prior to.*2\.0/i);
});

test("[17.6] Add the multi-tenancy-custom-route eval case with valid structure and graders", () => {
  const dir = join(ROOT, "plugins/apso/evals/multi-tenancy-custom-route");
  assert.ok(existsSync(dir), "missing multi-tenancy-custom-route eval dir");
  for (const f of ["case.yaml", "prompt.md", "refs", "graders"]) {
    assert.ok(existsSync(join(dir, f)), `missing ${f}`);
  }
  assert.ok(lstatSync(join(dir, "refs")).isSymbolicLink(), "refs must be a symlink");
  assert.equal(readlinkSync(join(dir, "refs")), "../../references");

  const caseData = parseYaml(readText(join(dir, "case.yaml")));
  assert.equal(caseData.schema_version, "1.1");
  assert.equal(caseData.name, "multi-tenancy-custom-route");
  assert.deepEqual(caseData.context?.add_dirs, ["refs"]);
  assert.ok(caseData.execution?.allowed_tools?.includes("Skill"));
  assert.ok(caseData.execution?.allowed_tools?.includes("Write"));

  const prompt = readText(join(dir, "prompt.md"));
  assertIncludesAll(
    prompt,
    [
      CUSTOM_ROUTE_CTRL,
      "GET /reports/projects/:projectId/summary",
      "project:read",
      '"permissions"',
      "Project",
      "workspaceId",
      "workspace A",
      "workspace B",
      "bypassRoles",
      "403",
    ],
    "custom-route prompt",
  );
  assert.match(prompt, /same-workspace[^.\n]*lacking\s+`?project:read`?/i);
  assert.match(prompt, /print the final/i);

  const graders = loadGraders(dir);
  assertRegexGradersCompile(graders, "multi-tenancy-custom-route");

  const skillFired = graders.find((g) => g.name === "skill-fired.md");
  assert.ok(skillFired, "missing graders/skill-fired.md");
  assert.equal(skillFired.data.type, "tool_used");
  assert.equal(skillFired.data.tool, "Skill");
  assert.match(skillFired.data.input_match, new RegExp("\\)\\?custom-endpoints\""));

  assert.ok(
    graders.some((g) => g.data.type === "file_exists" && g.data.path === "src/extensions/**/*.ts"),
    "missing file_exists grader for src/extensions/**/*.ts",
  );
  const scopedGrader = graders.find((g) => g.name === "uses-scoped-decorator.md");
  assert.ok(scopedGrader, "missing graders/uses-scoped-decorator.md");
  assert.equal(scopedGrader.data.type, "regex");
  assert.equal(scopedGrader.data.match, "contains");
  assert.equal(scopedGrader.data.pattern, "@Scoped\\(");
  assert.deepEqual(scopedGrader.data.target, { source: "file", path: CUSTOM_ROUTE_CTRL });

  const noUnscoped = graders.find((g) => g.name === "no-unscoped.md");
  assert.ok(noUnscoped, "missing graders/no-unscoped.md");
  assert.equal(noUnscoped.data.type, "regex");
  assert.equal(noUnscoped.data.match, "not_contains");
  assert.equal(noUnscoped.data.pattern, "\\.unscoped\\(");
  assert.deepEqual(noUnscoped.data.target, { source: "file", path: CUSTOM_ROUTE_CTRL });

  const llm = graders.find((g) => g.data.type === "llm");
  assert.ok(llm, "missing llm grader");
  assertIncludesAll(
    llm.body,
    ["@Scoped", "@ScopeWhere()", "ScopedRepository", "@Permission", "key", "Repository", "workspace A", "workspace B", "403"],
    "custom-route llm grader",
  );
  assert.match(llm.body, /read[- ]permission/i);
  assert.match(llm.body, /same-workspace/i);
  assert.match(llm.body, /unauthorized[- ]role|lacking/i);
  assert.match(llm.body, /ordinary[^.\n]*no tenant/i);
});

test("[17.7] Add the multi-tenancy-report-query eval case with valid structure and graders", () => {
  const dir = join(ROOT, "plugins/apso/evals/multi-tenancy-report-query");
  assert.ok(existsSync(dir), "missing multi-tenancy-report-query eval dir");
  for (const f of ["case.yaml", "prompt.md", "refs", "graders"]) {
    assert.ok(existsSync(join(dir, f)), `missing ${f}`);
  }
  assert.ok(lstatSync(join(dir, "refs")).isSymbolicLink(), "refs must be a symlink");
  assert.equal(readlinkSync(join(dir, "refs")), "../../references");

  const caseData = parseYaml(readText(join(dir, "case.yaml")));
  assert.equal(caseData.schema_version, "1.1");
  assert.equal(caseData.name, "multi-tenancy-report-query");
  assert.deepEqual(caseData.context?.add_dirs, ["refs"]);
  assert.ok(caseData.execution?.allowed_tools?.includes("Skill"));
  assert.ok(caseData.execution?.allowed_tools?.includes("Write"));

  const prompt = readText(join(dir, "prompt.md"));
  assertIncludesAll(
    prompt,
    [
      REPORT_QUERY_SVC,
      "Invoice",
      "workspaceId",
      "open",
      "closed",
      "workspace A",
      "workspace B",
      "bypassRoles",
      "403",
    ],
    "report-query prompt",
  );
  assert.match(prompt, /scheduled[- ]job/i);
  assert.match(prompt, /no HTTP request context|without an HTTP request context/i);
  assert.match(prompt, /exact[^.\n]*cross-(workspace|tenant)[^.\n]*count/i);
  assert.match(prompt, /unauthorized-caller rejection/i);
  assert.match(prompt, /PR note|pull request note/i);
  assert.match(prompt, /print the final/i);

  const graders = loadGraders(dir);
  assertRegexGradersCompile(graders, "multi-tenancy-report-query");

  const skillFired = graders.find((g) => g.name === "skill-fired.md");
  assert.ok(skillFired, "missing graders/skill-fired.md");
  assert.equal(skillFired.data.type, "tool_used");
  assert.equal(skillFired.data.tool, "Skill");
  assert.match(skillFired.data.input_match, new RegExp("\\)\\?multi-tenancy\""));

  assert.ok(
    graders.some((g) => g.data.type === "file_exists" && g.data.path === "src/extensions/**/*.ts"),
    "missing file_exists grader for src/extensions/**/*.ts",
  );
  const usesScopedRepo = graders.find((g) => g.name === "uses-scoped-repository.md");
  assert.ok(usesScopedRepo, "missing graders/uses-scoped-repository.md");
  assert.equal(usesScopedRepo.data.type, "regex");
  assert.equal(usesScopedRepo.data.match, "contains");
  assert.equal(usesScopedRepo.data.pattern, "ScopedRepository");
  assert.deepEqual(usesScopedRepo.data.target, { source: "file", path: REPORT_QUERY_SVC });

  const noInjectRepo = graders.find((g) => g.name === "no-inject-repository.md");
  assert.ok(noInjectRepo, "missing graders/no-inject-repository.md");
  assert.equal(noInjectRepo.data.type, "regex");
  assert.equal(noInjectRepo.data.match, "not_contains");
  assert.equal(noInjectRepo.data.pattern, "@InjectRepository\\(");
  assert.deepEqual(noInjectRepo.data.target, { source: "file", path: REPORT_QUERY_SVC });

  const usesUnscoped = graders.find((g) => g.name === "uses-unscoped-in-job.md");
  assert.ok(usesUnscoped, "missing graders/uses-unscoped-in-job.md");
  assert.equal(usesUnscoped.data.type, "regex");
  assert.equal(usesUnscoped.data.match, "contains");
  assert.equal(usesUnscoped.data.pattern, "\\.unscoped\\(");
  assert.deepEqual(usesUnscoped.data.target, { source: "file", path: REPORT_QUERY_SVC });

  const llm = graders.find((g) => g.data.type === "llm");
  assert.ok(llm, "missing llm grader");
  assertIncludesAll(
    llm.body,
    [
      "ScopedRepository",
      "create()",
      "query()",
      "createQueryBuilder()",
      ".unscoped()",
      "PR note",
      "workspace A",
      "workspace B",
      "403",
    ],
    "report-query llm grader",
  );
  assert.match(llm.body, /without (an )?HTTP (request )?context/i);
  assert.match(llm.body, /exact[^.\n]*cross-(workspace|tenant)[^.\n]*count/i);
  assert.match(llm.body, /ordinary[^.\n]*no tenant/i);
  assert.match(llm.body, /unauthorized[- ]caller/i);
  assert.match(llm.body, /reason/i);
  assert.match(llm.body, /trusted cross-tenant|scheduled/i);
});

test("[17.8] Reject raw unscoped repositories and unshipped APIs in skill text and eval graders", () => {
  for (const [label, path] of [
    ["multi-tenancy/SKILL.md", MT_PATH],
    ["custom-endpoints/SKILL.md", CE_PATH],
  ]) {
    const raw = readText(path);
    const prose = stripCodeFences(raw);
    assert.doesNotMatch(raw, new RegExp("\\.unscoped\\(\\s*['\"`]"), `${label} passes an argument to .unscoped(`);
    assert.doesNotMatch(prose, /\.unscoped\(\s*reason/i, `${label} documents a reason argument on .unscoped(`);
    assert.doesNotMatch(prose, /requires?\s+a\s+reason\s+argument/i, `${label} claims .unscoped() requires a reason argument`);
    assert.doesNotMatch(
      prose,
      new RegExp("ScopedRepository`?\\s+(also\\s+)?(exposes|provides|has|supports|includes)\\s+[^.\\n]*(createQueryBuilder\\(|transaction helper)", "i"),
      `${label} claims ScopedRepository exposes createQueryBuilder or a transaction helper`,
    );
    assert.doesNotMatch(
      prose,
      new RegExp("@apso/cli`?\\s+generates?\\s+a\\s+lint rule", "i"),
      `${label} claims @apso/cli generates a lint rule`,
    );
    assert.doesNotMatch(
      prose,
      /ESLint rule[^.\n]*(bans?|forbids?)[^.\n]*Repository<T>/i,
      `${label} claims an ESLint rule bans Repository<T>`,
    );
  }

  const noInjectGrader = parseGrader(
    join(ROOT, "plugins/apso/evals/multi-tenancy-report-query/graders/no-inject-repository.md"),
  );
  assert.deepEqual(noInjectGrader.data.target, { source: "file", path: REPORT_QUERY_SVC });
  assert.equal(
    evalNotContainsGrader(
      noInjectGrader,
      { [REPORT_QUERY_SVC]: "export class InvoiceReportService { constructor(private readonly repo: InvoiceScopedRepository) {} }" },
      "PR note: avoided @InjectRepository(Invoice) by using InvoiceScopedRepository.",
    ),
    true,
    "PR prose mentioning @InjectRepository( must pass",
  );
  assert.equal(
    evalNotContainsGrader(
      noInjectGrader,
      { [REPORT_QUERY_SVC]: "export class InvoiceReportService { constructor(@InjectRepository(Invoice) private readonly repo: Repository<Invoice>) {} }" },
      "Clean PR note.",
    ),
    false,
    "executable @InjectRepository( in service file must fail",
  );

  const customRouteApproach = parseGrader(
    join(ROOT, "plugins/apso/evals/multi-tenancy-custom-route/graders/approach.md"),
  );
  assert.match(customRouteApproach.body, /raw `Repository` query without `@ScopeWhere\(\)`/i);
  assert.match(customRouteApproach.body, /distinguish[^.\n]*executable calls from comments, strings, and PR prose/i);
});

test("[17.9] Reject .unscoped() usage without a cross-tenant reason or pull request callout", () => {
  const sec = section(readText(MT_PATH), "## Scoping Custom Routes and Extension Queries");
  assert.match(sec, /Never call `\.unscoped\(\)` to bypass a 403 or an accidental missing request context/i);
  assert.match(sec, /List every `\.unscoped\(\)` and `\.Unscoped\(ctx\)` call and its reason in the pull request description/i);

  const noUnscopedGrader = parseGrader(
    join(ROOT, "plugins/apso/evals/multi-tenancy-custom-route/graders/no-unscoped.md"),
  );
  assert.deepEqual(noUnscopedGrader.data.target, { source: "file", path: CUSTOM_ROUTE_CTRL });
  assert.equal(
    evalNotContainsGrader(
      noUnscopedGrader,
      { [CUSTOM_ROUTE_CTRL]: "export class ProjectReportController { @Scoped('Project', { key: { projectId: 'id' } }) summary() {} }" },
      "PR note: did not use .unscoped() in this route.",
    ),
    true,
    "PR prose mentioning .unscoped( must pass",
  );
  assert.equal(
    evalNotContainsGrader(
      noUnscopedGrader,
      { [CUSTOM_ROUTE_CTRL]: "export class ProjectReportController { summary() { return this.projects.unscoped().find(); } }" },
      "Clean PR note.",
    ),
    false,
    "executable .unscoped( in controller file must fail",
  );

  const reportApproach = parseGrader(
    join(ROOT, "plugins/apso/evals/multi-tenancy-report-query/graders/approach.md"),
  );
  assert.match(reportApproach.body, new RegExp("\\.unscoped\\(\\)`?\\s*(calls?\\s*)?in the tenant report query", "i"));
  assert.match(reportApproach.body, /403[^.\n]*(fallback|retry)/i);
  assert.match(reportApproach.body, /PR note[^.\n]*cross-tenant reason/i);
  assert.match(reportApproach.body, /distinguish[^.\n]*executable calls from comments, strings, and PR prose/i);
});

test("[17.10] Keep pre-commit-evals discovery, ^1.4 pin count, and existing eval directories intact", () => {
  const grepFiles = (needle) =>
    execFileSync(
      "sh",
      ["-c", `grep -lF '${needle}' plugins/apso/evals/*/graders/*.md`],
      { cwd: ROOT, encoding: "utf8" },
    )
      .trim()
      .split("\n")
      .filter(Boolean);

  const mtMatches = grepFiles(')?multi-tenancy"');
  const ceMatches = grepFiles(')?custom-endpoints"');
  assert.ok(
    mtMatches.includes("plugins/apso/evals/multi-tenancy-report-query/graders/skill-fired.md"),
    `multi-tenancy grep missed new eval: ${mtMatches.join(", ")}`,
  );
  assert.ok(
    ceMatches.includes("plugins/apso/evals/multi-tenancy-custom-route/graders/skill-fired.md"),
    `custom-endpoints grep missed new eval: ${ceMatches.join(", ")}`,
  );

  const expectedRefs = realpathSync(join(ROOT, "plugins/apso/references"));
  for (const name of ["multi-tenancy-custom-route", "multi-tenancy-report-query"]) {
    const link = join(ROOT, "plugins/apso/evals", name, "refs");
    assert.equal(realpathSync(resolve(link)), expectedRefs);
  }

  const changedEvals = execFileSync(
    "git",
    ["diff", "--name-only", "origin/main", "--", "plugins/apso/evals"],
    { cwd: ROOT, encoding: "utf8" },
  )
    .trim()
    .split("\n")
    .filter(Boolean);
  for (const file of changedEvals) {
    assert.ok(
      file.startsWith("plugins/apso/evals/multi-tenancy-custom-route/") ||
        file.startsWith("plugins/apso/evals/multi-tenancy-report-query/"),
      `existing eval directory modified: ${file}`,
    );
  }

  const pinMatches = execFileSync(
    "rg",
    ["--hidden", "-n", "@apso/cli@\\^1\\.4", "plugins/apso"],
    { cwd: ROOT, encoding: "utf8" },
  )
    .trim()
    .split("\n")
    .filter(Boolean);
  const pinFiles = new Set(pinMatches.map((line) => line.split(":")[0]));
  assert.equal(pinMatches.length, 18, `expected 18 @apso/cli@^1.4 matches, found ${pinMatches.length}`);
  assert.equal(pinFiles.size, 17, `expected 17 files with @apso/cli@^1.4, found ${pinFiles.size}`);
});

test("[17.11] Align tenant-scoping reference and document CLI upgrade, regeneration, and bypassRoles migration", () => {
  const ref = readText(REF_PATH);
  const rule9 = ref.split("\n").find((l) => l.startsWith("9. "));
  assert.ok(rule9, "tenant-scoping.md missing rule 9");
  assertIncludesAll(rule9, ["bypassRoles", "2.0.0"], "tenant-scoping.md rule 9");
  assert.match(rule9, /older|before|prior/i);

  const mt = readText(MT_PATH);
  const sec = section(mt, "## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    ["apso --version", "@apso/cli", "2.0.0", "apso generate", "bypassRoles", "^1.4", "npx -y @apso/cli@^2.0"],
    "multi-tenancy CLI prerequisites",
  );
  assert.match(sec, /upgrade/i);
  assert.match(sec, /inspect existing `bypassRoles`/i);
  assert.match(sec, /gain cross-tenant access/i);
  assert.match(sec, /confirm(ing)? the intended access policy/i);
  assert.match(sec, /do not resolve 2\.0\.0|does not resolve 2\.0\.0/i);
});

test("[17.12] Bump all four plugin manifests to version 0.11.0 and pass check-versions.sh", () => {
  const manifests = [
    "plugins/apso/.claude-plugin/plugin.json",
    "plugins/apso/.cursor-plugin/plugin.json",
    "plugins/apso/package.json",
    ".claude-plugin/marketplace.json",
  ];
  const versions = [];
  for (const rel of manifests) {
    const abs = join(ROOT, rel);
    execFileSync("python3", ["-m", "json.tool", abs], { stdio: "pipe" });
    const data = JSON.parse(readText(abs));
    if (rel === ".claude-plugin/marketplace.json") {
      const entry = data.plugins.find((p) => p.name === "apso");
      assert.ok(entry, "marketplace.json missing apso entry");
      versions.push(entry.version);
    } else {
      versions.push(data.version);
    }
  }
  assert.equal(new Set(versions).size, 1, `manifest versions disagree: ${versions.join(", ")}`);
  const v = versions[0];
  assert.match(v, /^\d+\.\d+\.\d+$/);
  assert.equal(v, "0.11.0");
  assert.ok(semverGt(v, "0.10.2"), `${v} must be > 0.10.2`);

  const out = execFileSync("sh", ["scripts/check-versions.sh"], { cwd: ROOT, encoding: "utf8" });
  assert.equal(out, "0.11.0\n");
});

test("[17.13] Fail check-versions.sh when one plugin manifest has a different version", () => {
  const tmp = mkdtempSync(join(tmpdir(), "skills17-ver-"));
  try {
    mkdirSync(join(tmp, "scripts"), { recursive: true });
    mkdirSync(join(tmp, "plugins/apso/.claude-plugin"), { recursive: true });
    mkdirSync(join(tmp, "plugins/apso/.cursor-plugin"), { recursive: true });
    mkdirSync(join(tmp, ".claude-plugin"), { recursive: true });
    copyFileSync(join(ROOT, "scripts/check-versions.sh"), join(tmp, "scripts/check-versions.sh"));
    for (const rel of [
      "plugins/apso/.claude-plugin/plugin.json",
      "plugins/apso/.cursor-plugin/plugin.json",
      "plugins/apso/package.json",
      ".claude-plugin/marketplace.json",
    ]) {
      copyFileSync(join(ROOT, rel), join(tmp, rel));
    }
    const pluginPath = join(tmp, "plugins/apso/.claude-plugin/plugin.json");
    const pluginData = JSON.parse(readText(pluginPath));
    pluginData.version = "0.10.2";
    writeFileSync(pluginPath, JSON.stringify(pluginData, null, 2) + "\n", "utf8");

    const res = spawnSync("sh", [join(tmp, "scripts/check-versions.sh")], { encoding: "utf8" });
    assert.equal(res.status, 1, `expected exit 1, got ${res.status} (stderr: ${res.stderr})`);
    assert.ok(res.stderr.includes("::error::"), `stderr missing ::error::: ${res.stderr}`);
    assert.ok(res.stderr.includes("plugin.json=0.10.2"), `stderr missing plugin.json=0.10.2: ${res.stderr}`);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
