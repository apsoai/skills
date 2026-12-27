// Acceptance tests for features/50.feature. One test per scenario, named by its ID.
// Run from the repo root: node --test features/50.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const CHECK_SCRIPT = "scripts/check-versions.sh";
const MARKETPLACE_MANIFEST = ".claude-plugin/marketplace.json";
const MANIFESTS = [
  "plugins/apso/package.json",
  "plugins/apso/.claude-plugin/plugin.json",
  "plugins/apso/.cursor-plugin/plugin.json",
  MARKETPLACE_MANIFEST,
];

function makeVersionTree(t) {
  const dir = mkdtempSync(join(tmpdir(), "skills-50-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  for (const rel of [CHECK_SCRIPT, ...MANIFESTS]) {
    const dest = join(dir, rel);
    mkdirSync(dirname(dest), { recursive: true });
    copyFileSync(join(ROOT, rel), dest);
  }
  return dir;
}

function setVersion(dir, rel, version) {
  const path = join(dir, rel);
  const data = JSON.parse(readFileSync(path, "utf8"));
  if (rel === MARKETPLACE_MANIFEST) {
    const entries = data.plugins.filter((entry) => entry.name === "apso");
    assert.equal(entries.length, 1, `expected 1 apso entry in ${rel}, got ${entries.length}`);
    entries[0].version = version;
  } else {
    data.version = version;
  }
  writeFileSync(path, `${JSON.stringify(data, null, 2)}\n`, "utf8");
}

function setAllVersions(dir, version) {
  for (const rel of MANIFESTS) setVersion(dir, rel, version);
}

function runCheck(dir) {
  const result = spawnSync("sh", [join(dir, CHECK_SCRIPT)], {
    cwd: dir,
    encoding: "utf8",
  });
  assert.ifError(result.error);
  return result;
}

function assertInvalidSemver(result, label) {
  assert.equal(result.status, 1, `${label}: expected exit 1, got ${result.status} (stderr: ${JSON.stringify(result.stderr)})`);
  assert.equal(result.stdout, "", `${label}: expected empty stdout`);
  assert.ok(result.stderr.includes("::error::"), `${label}: stderr lacks ::error:: (${JSON.stringify(result.stderr)})`);
  assert.ok(
    result.stderr.includes("is not valid semver (X.Y.Z)"),
    `${label}: stderr lacks "is not valid semver (X.Y.Z)" (${JSON.stringify(result.stderr)})`,
  );
}

function stripYamlScalar(value) {
  const trimmed = value.trim();
  if ((trimmed.startsWith('"') && trimmed.endsWith('"')) || (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
    return trimmed.slice(1, -1);
  }
  return trimmed.replace(/\s+#.*$/, "").trim();
}

function parseReleaseGuardSteps(yaml) {
  const lines = yaml.split(/\r?\n/);
  const jobStart = lines.findIndex((line) => /^  release-guard:\s*(?:#.*)?$/.test(line));
  assert.ok(jobStart >= 0, 'workflow lacks "release-guard" job');

  let jobEnd = lines.length;
  for (let i = jobStart + 1; i < lines.length; i += 1) {
    if (/^(?:[^\s#]|  [^\s#])/.test(lines[i])) {
      jobEnd = i;
      break;
    }
  }

  const jobLines = lines.slice(jobStart + 1, jobEnd);
  const stepsStart = jobLines.findIndex((line) => /^    steps:\s*(?:#.*)?$/.test(line));
  assert.ok(stepsStart >= 0, '"release-guard" job lacks "steps"');

  const steps = [];
  let current = null;
  for (let i = stepsStart + 1; i < jobLines.length; i += 1) {
    const line = jobLines[i];
    if (/^      - /.test(line)) {
      current = [line.replace(/^      - /, "        ")];
      steps.push(current);
    } else if (/^    [^\s#]/.test(line)) {
      break;
    } else if (current) {
      current.push(line);
    }
  }

  return steps.map((stepLines) => {
    let uses = null;
    const runCommands = [];
    for (let i = 0; i < stepLines.length; i += 1) {
      const usesMatch = stepLines[i].match(/^        uses:\s*(.+)$/);
      if (usesMatch) uses = stripYamlScalar(usesMatch[1]);

      const runMatch = stepLines[i].match(/^        run:\s*(.*)$/);
      if (runMatch) {
        const rhs = runMatch[1].trim();
        if (/^[|>][-+]?$/.test(rhs)) {
          while (i + 1 < stepLines.length && (stepLines[i + 1].trim() === "" || /^          /.test(stepLines[i + 1]))) {
            i += 1;
            const cmd = stepLines[i].trim();
            if (cmd && !cmd.startsWith("#")) runCommands.push(cmd);
          }
        } else {
          const cmd = stripYamlScalar(rhs);
          if (cmd && !cmd.startsWith("#")) runCommands.push(cmd);
        }
      }
    }
    return { uses, runCommands };
  });
}

test("[50.1] Accept matching valid X.Y.Z versions in all four manifests", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.10.2");
  const result = runCheck(dir);
  assert.equal(result.status, 0, `expected exit 0, got ${result.status} (stderr: ${JSON.stringify(result.stderr)})`);
  assert.equal(result.stdout, "0.10.2\n");
  assert.equal(result.stderr, "");
});

test("[50.2] Reject four manifests that share a version with a trailing newline", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.8.12\n");
  assertInvalidSemver(runCheck(dir), 'shared "0.8.12\\n"');
});

test("[50.3] Reject one manifest that differs only by a trailing newline", (t) => {
  const dir = makeVersionTree(t);
  for (const target of MANIFESTS) {
    setAllVersions(dir, "0.8.12");
    setVersion(dir, target, "0.8.12\n");
    const result = runCheck(dir);
    assert.equal(
      result.status,
      1,
      `${target}: expected exit 1, got ${result.status} (stderr: ${JSON.stringify(result.stderr)})`,
    );
    assert.equal(result.stdout, "", `${target}: expected empty stdout`);
    assert.ok(result.stderr.includes("::error::"), `${target}: stderr lacks ::error:: (${JSON.stringify(result.stderr)})`);
    assert.ok(result.stderr.includes("must agree"), `${target}: stderr lacks "must agree" (${JSON.stringify(result.stderr)})`);
  }
});

test("[50.4] Reject four manifests that share a version with two trailing newlines", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.8.12\n\n");
  assertInvalidSemver(runCheck(dir), 'shared "0.8.12\\n\\n"');
});

test("[50.5] Reject four manifests that share a version with trailing CRLF", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.8.12\r\n");
  assertInvalidSemver(runCheck(dir), 'shared "0.8.12\\r\\n"');
});

test("[50.6] Reject four manifests that share a version ending in the suffix x", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.8.12x");
  assertInvalidSemver(runCheck(dir), 'shared "0.8.12x"');
});

test("[50.7] Reject four manifests that share a version ending in newline and x", (t) => {
  const dir = makeVersionTree(t);
  setAllVersions(dir, "0.8.12\nx");
  assertInvalidSemver(runCheck(dir), 'shared "0.8.12\\nx"');
});

test("[50.8] Run features/50.test.mjs in the plugin-release-guard workflow", () => {
  const workflowPath = join(ROOT, ".github/workflows/plugin-release-guard.yml");
  const steps = parseReleaseGuardSteps(readFileSync(workflowPath, "utf8"));
  const setupNodeIndex = steps.findIndex((step) => step.uses === "actions/setup-node@v4");
  assert.ok(setupNodeIndex >= 0, 'release-guard job lacks a step using "actions/setup-node@v4"');
  const testStepIndex = steps.findIndex(
    (step, index) => index > setupNodeIndex && step.runCommands.includes("node --test features/50.test.mjs"),
  );
  assert.ok(
    testStepIndex > setupNodeIndex,
    'release-guard job lacks a step running "node --test features/50.test.mjs" after "actions/setup-node@v4"',
  );
});
