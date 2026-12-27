// Checks for features/17.feature. One test per scenario, named by its ID.
// Run from the repo root: node --test features/17.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  existsSync,
  lstatSync,
  readFileSync,
  readdirSync,
  readlinkSync,
  realpathSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const MT_PATH = join(ROOT, "plugins/apso/skills/multi-tenancy/SKILL.md");
const CE_PATH = join(ROOT, "plugins/apso/skills/custom-endpoints/SKILL.md");
const REF_PATH = join(ROOT, "plugins/apso/references/tenant-scoping.md");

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

function parseGrader(filePath) {
  const raw = readText(filePath);
  const m = raw.match(/^---\n([\s\S]*?)\n---\n?([\s\S]*)$/);
  assert.ok(m, `${filePath} must have YAML frontmatter`);
  return { meta: m[1], body: m[2] };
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

test("[17.1] Document @Scoped and @ScopeWhere for custom routes in multi-tenancy", () => {
  const sec = section(readText(MT_PATH), "## Scoping Custom Routes and Extension Queries");
  assert.equal(readText(MT_PATH).split("## Scoping Custom Routes and Extension Queries").length - 1, 1, "scoping guidance must have one canonical section");
  assert.ok(sec, "multi-tenancy/SKILL.md lacks ## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    [
      "@apso/cli",
      "2.0.0",
      "@Scoped('<Entity>')",
      "{ key: { param: 'col' } }",
      "@ScopeWhere()",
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
  assert.match(sec, /every TypeORM query/i);
  assert.match(sec, /reads by key|single-row reads?/i);
  assert.match(sec, /@ScopeWhere\(\)[^.\n]*without\s+`@Scoped`|without\s+`@Scoped`[^.\n]*500/i);
  assert.match(sec, /missing key param|does not name the key/i);
  assert.match(sec, /unknown or unscoped entity|not a tenant-scoped entity/i);
  assert.match(sec, /class definition time|when the controller class is defined/i);
  assert.match(sec, /(never|do not|don't|forbid)[^.\n]*(body|query)[^.\n]*tenant|tenant ID[^.\n]*(body|query)/i);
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
  assert.match(sec, /root entity only/i);
  assert.match(sec, /skip tenant checks/i);
  assert.match(sec, /SERIALIZABLE/);
});

test("[17.3] Restrict unscoped access to authorized cross-tenant code and require PR disclosure", () => {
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
    ["workspace A", "workspace B", "403", "services.ErrForbidden", "apso test access"],
    "multi-tenancy testing checklist",
  );
  assert.match(sec, /seed/i);
  assert.match(sec, /exact/i);
  assert.match(sec, /denied or excluded|excluded or denied/i);
  assert.match(sec, /write(s| rows)?/i);
  assert.match(sec, /authorized execution/i);
  assert.match(sec, /unauthorized rejection/i);
  assert.match(sec, /local database/i);
});

test("[17.5] Align custom-endpoints and multi-tenancy metadata with the scoped extension rules", () => {
  const ce = readText(CE_PATH);
  const mt = readText(MT_PATH);

  assert.equal(ce.split("## Tenant Scoping in Extensions").length - 1, 1, "extension guidance must have one canonical section");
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
      "2.0.0",
      "workspace A",
      "workspace B",
      "ProjectScopedRepository",
    ],
    "custom-endpoints Tenant Scoping in Extensions",
  );
  assert.match(tenantSec, /@Scoped\(/);
  assert.match(tenantSec, /@ScopeWhere\(\)/);
  assert.match(tenantSec, /succe(ss|eds)/i);
  assert.match(tenantSec, /exclud|deni/i);
  // Ensure the scoped repository example does not invoke create/query/createQueryBuilder on a ScopedRepository instance.
  const codeBlocks = [...tenantSec.matchAll(/```(?:typescript|ts)\n([\s\S]*?)```/g)].map((m) => m[1]);
  assert.ok(codeBlocks.length >= 2, "expected controller and service TypeScript code blocks");
  const serviceBlock = codeBlocks.find((b) => b.includes("ProjectScopedRepository"));
  assert.ok(serviceBlock, "expected a ProjectScopedRepository service example");
  assert.doesNotMatch(
    serviceBlock,
    /this\.projects\.(create|query|createQueryBuilder)\(/,
    "ScopedRepository example must not call create(), query(), or createQueryBuilder()",
  );

  for (const heading of [
    "## Pattern 2: Aggregation Endpoint",
    "## Pattern 3: Bulk Operations",
    "## Pattern 6: Report Query (hand-written SQL)",
  ]) {
    const p = section(ce, heading);
    assert.ok(p, `missing ${heading}`);
    assert.match(p, /raw SQL|query-builder|query builder/i, `${heading} must be labeled raw SQL / query-builder`);
    assert.match(p, /\$1|:org/, `${heading} must reference $1 or :org filtering`);
    assert.match(p, /verified (auth|tenant|filter)|ScopeWhere/i, `${heading} must tie filter to verified auth context`);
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
    "## Pattern 5: Nested Resource Endpoints",
    "## Pattern 7: Agent-callable action (MCP tool)",
  ]) {
    const p = section(ce, heading);
    assert.ok(p, `missing ${heading}`);
    assert.match(p, /2\.0\.0/, `${heading} must note @apso/cli 2.0.0+ scoped helpers`);
    assert.match(p, /@Scoped|ScopedRepository|@ScopeWhere/, `${heading} must name scoped helpers`);
  }

  const fm = frontmatter(mt);
  assertIncludesAll(fm, ["@Scoped", "ScopedRepository"], "multi-tenancy frontmatter description");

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

  const caseYaml = readText(join(dir, "case.yaml"));
  assert.match(caseYaml, /schema_version:\s*"1\.1"/);
  assert.match(caseYaml, /name:\s*multi-tenancy-custom-route/);
  assert.match(caseYaml, /add_dirs:\s*\[refs\]/);
  assert.match(caseYaml, /allowed_tools:\s*\[[^\]]*\bSkill\b[^\]]*\bWrite\b[^\]]*\]/);

  const prompt = readText(join(dir, "prompt.md"));
  assertIncludesAll(prompt, ["src/extensions/", "Project", "workspaceId", "workspace A", "workspace B", "403"], "custom-route prompt");
  assert.match(prompt, /\/reports\/projects\/:projectId\/summary/);
  assert.match(prompt, /print the final/i);

  const graders = loadGraders(dir);
  const skillFired = graders.find((g) => g.name === "skill-fired.md");
  assert.ok(skillFired, "missing graders/skill-fired.md");
  assert.match(skillFired.meta, /type:\s*tool_used/);
  assert.match(skillFired.meta, /tool:\s*Skill/);
  assert.match(skillFired.meta, /\)\?custom-endpoints"/);

  assert.ok(
    graders.some((g) => /type:\s*file_exists/.test(g.meta) && /src\/extensions\/\*\*\/\*\.ts/.test(g.meta)),
    "missing file_exists grader for src/extensions/**/*.ts",
  );
  assert.ok(
    graders.some((g) => /type:\s*regex/.test(g.meta) && /match:\s*contains/.test(g.meta) && g.meta.includes("@Scoped\\(")),
    "missing regex contains @Scoped\\( grader",
  );
  assert.ok(
    graders.some((g) => /type:\s*regex/.test(g.meta) && /match:\s*not_contains/.test(g.meta) && g.meta.includes("\\.unscoped\\(")),
    "missing regex not_contains \\.unscoped\\( grader",
  );
  const llm = graders.find((g) => /type:\s*llm/.test(g.meta));
  assert.ok(llm, "missing llm grader");
  assertIncludesAll(
    llm.body,
    ["@Scoped", "@ScopeWhere()", "ScopedRepository", "key", "workspace A", "workspace B", "403"],
    "custom-route llm grader",
  );
});

test("[17.7] Add the multi-tenancy-report-query eval case with valid structure and graders", () => {
  const dir = join(ROOT, "plugins/apso/evals/multi-tenancy-report-query");
  assert.ok(existsSync(dir), "missing multi-tenancy-report-query eval dir");
  for (const f of ["case.yaml", "prompt.md", "refs", "graders"]) {
    assert.ok(existsSync(join(dir, f)), `missing ${f}`);
  }
  assert.ok(lstatSync(join(dir, "refs")).isSymbolicLink(), "refs must be a symlink");
  assert.equal(readlinkSync(join(dir, "refs")), "../../references");

  const caseYaml = readText(join(dir, "case.yaml"));
  assert.match(caseYaml, /schema_version:\s*"1\.1"/);
  assert.match(caseYaml, /name:\s*multi-tenancy-report-query/);
  assert.match(caseYaml, /add_dirs:\s*\[refs\]/);
  assert.match(caseYaml, /allowed_tools:\s*\[[^\]]*\bSkill\b[^\]]*\bWrite\b[^\]]*\]/);

  const prompt = readText(join(dir, "prompt.md"));
  assertIncludesAll(prompt, ["src/extensions/", "Invoice", "workspaceId", "open", "closed", "workspace A", "workspace B"], "report-query prompt");
  assert.match(prompt, /scheduled[- ]job/i);
  assert.match(prompt, /PR note|pull request note/i);
  assert.match(prompt, /print the final/i);

  const graders = loadGraders(dir);
  const skillFired = graders.find((g) => g.name === "skill-fired.md");
  assert.ok(skillFired, "missing graders/skill-fired.md");
  assert.match(skillFired.meta, /type:\s*tool_used/);
  assert.match(skillFired.meta, /tool:\s*Skill/);
  assert.match(skillFired.meta, /\)\?multi-tenancy"/);

  assert.ok(
    graders.some((g) => /type:\s*file_exists/.test(g.meta) && /src\/extensions\/\*\*\/\*\.ts/.test(g.meta)),
    "missing file_exists grader for src/extensions/**/*.ts",
  );
  assert.ok(
    graders.some((g) => /type:\s*regex/.test(g.meta) && /match:\s*contains/.test(g.meta) && g.meta.includes("ScopedRepository")),
    "missing regex contains ScopedRepository grader",
  );
  assert.ok(
    graders.some((g) => /type:\s*regex/.test(g.meta) && /match:\s*not_contains/.test(g.meta) && g.meta.includes("@InjectRepository\\(")),
    "missing regex not_contains @InjectRepository\\( grader",
  );
  assert.ok(
    graders.some((g) => /type:\s*regex/.test(g.meta) && /match:\s*contains/.test(g.meta) && g.meta.includes("\\.unscoped\\(")),
    "missing regex contains \\.unscoped\\( grader",
  );
  const llm = graders.find((g) => /type:\s*llm/.test(g.meta));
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
  assert.match(llm.body, /unauthorized[- ]caller/i);
  assert.match(llm.body, /reason/i);
  assert.match(llm.body, /trusted cross-tenant|scheduled/i);
});

test("[17.8] Exclude unshipped scope guard APIs from the skill text", () => {
  for (const [label, path] of [
    ["multi-tenancy/SKILL.md", MT_PATH],
    ["custom-endpoints/SKILL.md", CE_PATH],
  ]) {
    const raw = readText(path);
    const prose = stripCodeFences(raw);
    assert.doesNotMatch(raw, /\.unscoped\(\s*['"`]/, `${label} passes an argument to .unscoped(`);
    assert.doesNotMatch(prose, /\.unscoped\(\s*reason/i, `${label} documents a reason argument on .unscoped(`);
    assert.doesNotMatch(prose, /requires?\s+a\s+reason\s+argument/i, `${label} claims .unscoped() requires a reason argument`);
    assert.doesNotMatch(
      prose,
      /ScopedRepository`?\s+(also\s+)?(exposes|provides|has|supports|includes)\s+[^.\n]*(createQueryBuilder\(|transaction helper)/i,
      `${label} claims ScopedRepository exposes createQueryBuilder or a transaction helper`,
    );
    assert.doesNotMatch(
      prose,
      /@apso\/cli`?\s+generates?\s+a\s+lint rule/i,
      `${label} claims @apso/cli generates a lint rule`,
    );
    assert.doesNotMatch(
      prose,
      /ESLint rule[^.\n]*(bans?|forbids?)[^.\n]*Repository<T>/i,
      `${label} claims an ESLint rule bans Repository<T>`,
    );
  }
});

test("[17.9] Keep pre-commit-evals discovery and existing eval directories intact", () => {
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
});

test("[17.10] Bump the plugin version to 0.11.0 in every manifest", () => {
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
});

test("[17.11] Align tenant-scoping reference and document CLI upgrade and regeneration", () => {
  const ref = readText(REF_PATH);
  const rule9 = ref.split("\n").find((l) => l.startsWith("9. "));
  assert.ok(rule9, "tenant-scoping.md missing rule 9");
  assertIncludesAll(rule9, ["bypassRoles", "2.0.0"], "tenant-scoping.md rule 9");
  assert.match(rule9, /older|before|prior/i);

  const mt = readText(MT_PATH);
  const sec = section(mt, "## Scoping Custom Routes and Extension Queries");
  assertIncludesAll(
    sec,
    ["apso --version", "@apso/cli", "2.0.0", "apso generate", "@apso/cli@^1.4", "npx -y @apso/cli@^2.0"],
    "multi-tenancy CLI prerequisites",
  );
  assert.match(sec, /upgrade/i);
  assert.match(sec, /do not resolve 2\.0\.0|does not resolve 2\.0\.0/i);
});
