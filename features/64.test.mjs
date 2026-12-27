// Acceptance tests for features/64.feature. One test per scenario, named by its ID.
// Run from the repo root: node --test features/64.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import {
  chmodSync,
  copyFileSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const EXPECTED_PIN = "@apso/cli@^2.1";
const EXPECTED_PIN_RG = "@apso/cli@\\^2\\.1";
const FORBIDDEN_PIN_RG = "@apso/cli@\\^?[01]\\.";
const FORBIDDEN_PIN_RE = /@apso\/cli@\^?[01]\./;
const BASE_VERSION = "0.10.2";
const NPM_FETCH_ARGS = [
  "--fetch-retries=1",
  "--fetch-retry-mintimeout=500",
  "--fetch-retry-maxtimeout=1000",
  "--fetch-timeout=10000",
];
const NPM_VIEW_TIMEOUT_MS = 30_000;
const NPX_TIMEOUT_MS = 60_000;
const MCP_RESPONSE_TIMEOUT_MS = 30_000;

const EXPECTED_PIN_FILES = [
  "plugins/apso/.mcp.json",
  "plugins/apso/hooks/check-cli.sh",
  "plugins/apso/skills/api-builder/SKILL.md",
  "plugins/apso/skills/audit-trail/SKILL.md",
  "plugins/apso/skills/auth-entities/SKILL.md",
  "plugins/apso/skills/auth-setup/SKILL.md",
  "plugins/apso/skills/billing-subscription/SKILL.md",
  "plugins/apso/skills/domain-events/SKILL.md",
  "plugins/apso/skills/file-storage/SKILL.md",
  "plugins/apso/skills/hierarchical-data/SKILL.md",
  "plugins/apso/skills/multi-tenancy/SKILL.md",
  "plugins/apso/skills/notification-system/SKILL.md",
  "plugins/apso/skills/schema-designer/SKILL.md",
  "plugins/apso/skills/schema-review/SKILL.md",
  "plugins/apso/skills/soft-delete/SKILL.md",
  "plugins/apso/skills/tagging-taxonomy/SKILL.md",
  "plugins/apso/skills/workflow-state/SKILL.md",
];

const MANIFEST_FILES = [
  "plugins/apso/.claude-plugin/plugin.json",
  "plugins/apso/.cursor-plugin/plugin.json",
  "plugins/apso/package.json",
  ".claude-plugin/marketplace.json",
];

const VALID_ENCRYPTION_FIXTURE = {
  version: 2,
  rootFolder: "src",
  language: "typescript",
  apiType: "Rest",
  primaryKeyType: "uuid",
  entities: [
    {
      name: "SecretNote",
      scopeBy: "organizationId",
      created_at: true,
      updated_at: true,
      fields: [
        { name: "organizationId", type: "uuid", nullable: false, index: true },
        {
          name: "email",
          type: "text",
          encrypted: true,
          blindIndex: true,
          nullable: false,
        },
      ],
    },
  ],
  relationships: [],
};

function formatOutput(stdout, stderr) {
  return `stdout:\n${stdout}\nstderr:\n${stderr}`;
}

function runSync(cmd, args, opts = {}) {
  const result = spawnSync(cmd, args, {
    encoding: "utf8",
    timeout: 30_000,
    ...opts,
  });
  if (result.error) {
    throw new Error(
      `${cmd} ${args.join(" ")} failed to run: ${result.error.message}\n${formatOutput(result.stdout ?? "", result.stderr ?? "")}`,
    );
  }
  return result;
}

function isProcessGroupAlive(pid) {
  try {
    process.kill(-pid, 0);
    return true;
  } catch (err) {
    return err.code !== "ESRCH";
  }
}

async function waitForExit(child, timeoutMs) {
  if (child.exitCode !== null || child.signalCode !== null) return true;
  return new Promise((resolve) => {
    const timer = setTimeout(() => resolve(false), timeoutMs);
    timer.unref?.();
    child.once("close", () => {
      clearTimeout(timer);
      resolve(true);
    });
  });
}

async function killProcessGroup(child) {
  if (!child.pid) return;
  const pid = child.pid;
  try {
    process.kill(-pid, "SIGTERM");
  } catch (err) {
    if (err.code === "ESRCH") return;
  }
  const exited = await waitForExit(child, 3_000);
  if (!exited || isProcessGroupAlive(pid)) {
    try {
      process.kill(-pid, "SIGKILL");
    } catch (err) {
      if (err.code !== "ESRCH") throw err;
    }
    await waitForExit(child, 2_000);
  }
}

async function runBounded(cmd, args, { cwd, env, timeoutMs = NPX_TIMEOUT_MS } = {}) {
  const child = spawn(cmd, args, {
    cwd,
    env,
    detached: true,
    stdio: ["ignore", "pipe", "pipe"],
  });
  let stdout = "";
  let stderr = "";
  let timedOut = false;
  child.stdout.setEncoding("utf8");
  child.stderr.setEncoding("utf8");
  child.stdout.on("data", (chunk) => {
    stdout += chunk;
  });
  child.stderr.on("data", (chunk) => {
    stderr += chunk;
  });

  const timer = setTimeout(() => {
    timedOut = true;
    void killProcessGroup(child);
  }, timeoutMs);
  timer.unref?.();

  try {
    const [status, signal] = await new Promise((resolve, reject) => {
      child.once("error", reject);
      child.once("close", (code, sig) => resolve([code, sig]));
    });
    return { status, signal, stdout, stderr, timedOut };
  } finally {
    clearTimeout(timer);
    if (child.exitCode === null && child.signalCode === null) {
      await killProcessGroup(child);
    } else if (child.pid && isProcessGroupAlive(child.pid)) {
      await killProcessGroup(child);
    }
  }
}

function compareSemver(a, b) {
  const pa = a.split(".").map((n) => Number.parseInt(n, 10));
  const pb = b.split(".").map((n) => Number.parseInt(n, 10));
  for (let i = 0; i < 3; i += 1) {
    if (pa[i] !== pb[i]) return pa[i] - pb[i];
  }
  return 0;
}

function withTempDir(prefix, fn) {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  try {
    return fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

async function withTempDirAsync(prefix, fn) {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  try {
    return await fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function makeNoApsoDir(parent) {
  const catPath = runSync("sh", ["-c", "command -v cat"]);
  assert.equal(catPath.status, 0, formatOutput(catPath.stdout, catPath.stderr));
  const dir = join(parent, "no-apso");
  mkdirSync(dir, { recursive: true });
  symlinkSync(catPath.stdout.trim(), join(dir, "cat"));
  return dir;
}

function makeWithApsoDir(parent) {
  const dir = join(parent, "with-apso");
  mkdirSync(dir, { recursive: true });
  const stub = join(dir, "apso");
  writeFileSync(stub, "#!/bin/sh\nexit 0\n", "utf8");
  chmodSync(stub, 0o755);
  return dir;
}

function copyRelativeFiles(srcRoot, dstRoot, relPaths) {
  for (const rel of relPaths) {
    const src = join(srcRoot, rel);
    const dst = join(dstRoot, rel);
    mkdirSync(dirname(dst), { recursive: true });
    copyFileSync(src, dst);
  }
}

function validateJsonFile(rootDir, relPath) {
  const result = runSync("python3", ["-m", "json.tool", relPath], { cwd: rootDir });
  assert.equal(
    result.status,
    0,
    `python3 -m json.tool failed for ${relPath}\n${formatOutput(result.stdout, result.stderr)}`,
  );
}

function checkNoPre2Pins(rootDir) {
  const result = runSync(
    "rg",
    ["--hidden", "-n", "--no-heading", FORBIDDEN_PIN_RG, "plugins/apso"],
    { cwd: rootDir },
  );
  if (result.status === 0) {
    throw new Error(`Found forbidden pre-2.0 @apso/cli pins:\n${result.stdout.trim()}`);
  }
  if (result.status !== 1) {
    throw new Error(
      `rg exited ${result.status} checking forbidden pins\n${formatOutput(result.stdout, result.stderr)}`,
    );
  }
}

function checkRequiredPins(rootDir) {
  checkNoPre2Pins(rootDir);

  const lineRes = runSync(
    "rg",
    ["--hidden", "-n", "--no-heading", EXPECTED_PIN_RG, "plugins/apso"],
    { cwd: rootDir },
  );
  assert.equal(
    lineRes.status,
    0,
    `rg exited ${lineRes.status} searching for ${EXPECTED_PIN}\n${formatOutput(lineRes.stdout, lineRes.stderr)}`,
  );
  const lines = lineRes.stdout.trim().split("\n").filter(Boolean);
  assert.equal(lines.length, 18, `Expected 18 matching lines, found ${lines.length}:\n${lineRes.stdout}`);

  const matchRes = runSync(
    "rg",
    ["--hidden", "-o", "--no-filename", EXPECTED_PIN_RG, "plugins/apso"],
    { cwd: rootDir },
  );
  assert.equal(
    matchRes.status,
    0,
    `rg exited ${matchRes.status} counting matches\n${formatOutput(matchRes.stdout, matchRes.stderr)}`,
  );
  const matches = matchRes.stdout.trim().split("\n").filter(Boolean);
  assert.equal(matches.length, 18, `Expected 18 total matches, found ${matches.length}`);

  const filesRes = runSync(
    "rg",
    ["--hidden", "-l", EXPECTED_PIN_RG, "plugins/apso"],
    { cwd: rootDir },
  );
  assert.equal(
    filesRes.status,
    0,
    `rg exited ${filesRes.status} listing matched files\n${formatOutput(filesRes.stdout, filesRes.stderr)}`,
  );
  const actualFiles = filesRes.stdout.trim().split("\n").filter(Boolean).sort();
  const expectedFiles = [...EXPECTED_PIN_FILES].sort();
  assert.deepEqual(actualFiles, expectedFiles);

  const authRes = runSync(
    "rg",
    ["-o", EXPECTED_PIN_RG, "plugins/apso/skills/auth-setup/SKILL.md"],
    { cwd: rootDir },
  );
  assert.equal(
    authRes.status,
    0,
    `rg exited ${authRes.status} checking auth-setup/SKILL.md\n${formatOutput(authRes.stdout, authRes.stderr)}`,
  );
  const authMatches = authRes.stdout.trim().split("\n").filter(Boolean);
  assert.equal(authMatches.length, 2, `Expected 2 matches in auth-setup/SKILL.md, found ${authMatches.length}`);
}

function checkManifestVersions(rootDir, baseVersion = BASE_VERSION) {
  for (const rel of MANIFEST_FILES) {
    validateJsonFile(rootDir, rel);
  }
  const plugin = JSON.parse(readFileSync(join(rootDir, "plugins/apso/.claude-plugin/plugin.json"), "utf8"));
  const cursor = JSON.parse(readFileSync(join(rootDir, "plugins/apso/.cursor-plugin/plugin.json"), "utf8"));
  const pkg = JSON.parse(readFileSync(join(rootDir, "plugins/apso/package.json"), "utf8"));
  const market = JSON.parse(readFileSync(join(rootDir, ".claude-plugin/marketplace.json"), "utf8"));
  const apsoEntries = (market.plugins ?? []).filter((entry) => entry.name === "apso");
  assert.equal(apsoEntries.length, 1, `Expected 1 apso entry in marketplace.json, found ${apsoEntries.length}`);

  const versions = [plugin.version, cursor.version, pkg.version, apsoEntries[0].version];
  for (const v of versions) {
    assert.equal(typeof v, "string", `Expected string version, got ${typeof v}`);
  }
  assert.equal(
    new Set(versions).size,
    1,
    `Manifest versions disagree: ${versions.join(", ")}`,
  );
  const version = versions[0];
  assert.match(version, /^\d+\.\d+\.\d+$/, `Version ${version} does not match X.Y.Z`);
  assert.ok(
    compareSemver(version, baseVersion) > 0,
    `Version ${version} must be strictly greater than base version ${baseVersion}`,
  );
  return version;
}

function extractTextFromMcpResult(result) {
  if (!result || !Array.isArray(result.content)) return "";
  return result.content
    .filter((item) => item && typeof item.text === "string")
    .map((item) => item.text)
    .join("\n");
}

function createMcpClient(spec) {
  const child = spawn("npx", ["-y", spec, "mcp", "serve"], {
    detached: true,
    stdio: ["pipe", "pipe", "pipe"],
  });
  let buffer = "";
  let stderr = "";
  let exitError = null;
  const pending = new Map();

  function failAll(err) {
    exitError = exitError ?? err;
    for (const { reject, timer } of pending.values()) {
      clearTimeout(timer);
      reject(exitError);
    }
    pending.clear();
  }

  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk) => {
    stderr += chunk;
  });

  child.stdout.setEncoding("utf8");
  child.stdout.on("data", (chunk) => {
    buffer += chunk;
    let newlineIndex = buffer.indexOf("\n");
    while (newlineIndex !== -1) {
      const line = buffer.slice(0, newlineIndex).trim();
      buffer = buffer.slice(newlineIndex + 1);
      newlineIndex = buffer.indexOf("\n");
      if (!line) continue;
      let message;
      try {
        message = JSON.parse(line);
      } catch {
        continue;
      }
      if (message && Object.hasOwn(message, "id") && pending.has(message.id)) {
        const entry = pending.get(message.id);
        pending.delete(message.id);
        clearTimeout(entry.timer);
        entry.resolve(message);
      }
    }
  });

  child.once("error", (err) => {
    failAll(new Error(`MCP server spawn error: ${err.message}\nstderr:\n${stderr}`));
  });
  child.once("close", (code, signal) => {
    failAll(
      new Error(`MCP server exited unexpectedly (code=${code}, signal=${signal})\nstderr:\n${stderr}`),
    );
  });

  return {
    send(message) {
      if (exitError) throw exitError;
      child.stdin.write(`${JSON.stringify(message)}\n`);
    },
    request(id, method, params, timeoutMs = MCP_RESPONSE_TIMEOUT_MS) {
      if (exitError) return Promise.reject(exitError);
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          pending.delete(id);
          reject(
            new Error(`Timed out after ${timeoutMs}ms waiting for MCP response id=${id} (${method})\nstderr:\n${stderr}`),
          );
        }, timeoutMs);
        timer.unref?.();
        pending.set(id, { resolve, reject, timer });
        child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
      });
    },
    getStderr() {
      return stderr;
    },
    async close() {
      if (!child.stdin.destroyed) child.stdin.end();
      await killProcessGroup(child);
    },
  };
}

test("[64.1] Update every @apso/cli@^1.4 pin in plugins/apso to @apso/cli@^2.1", () => {
  checkRequiredPins(ROOT);
});

test("[64.2] Emit the @apso/cli@^2.1 fallback range from check-cli.sh when apso is absent", () => {
  const syntax = runSync("sh", ["-n", "plugins/apso/hooks/check-cli.sh"], { cwd: ROOT });
  assert.equal(syntax.status, 0, formatOutput(syntax.stdout, syntax.stderr));

  withTempDir("skills64-hook-", (tmp) => {
    const noApso = makeNoApsoDir(tmp);
    const result = runSync("/bin/sh", ["plugins/apso/hooks/check-cli.sh"], {
      cwd: ROOT,
      env: { ...process.env, PATH: noApso },
    });
    assert.equal(result.status, 0, formatOutput(result.stdout, result.stderr));
    const parsed = JSON.parse(result.stdout);
    const context = parsed?.hookSpecificOutput?.additionalContext ?? "";
    assert.ok(
      context.includes("npx -y @apso/cli@^2.1 <command>"),
      `Expected additionalContext to contain npx -y @apso/cli@^2.1 <command>, got: ${JSON.stringify(context)}`,
    );
  });
});

test("[64.3] The plugin version is higher than before and the same in every manifest", () => {
  const version = checkManifestVersions(ROOT, BASE_VERSION);
  const check = runSync("sh", ["scripts/check-versions.sh"], { cwd: ROOT });
  assert.equal(check.status, 0, formatOutput(check.stdout, check.stderr));
  assert.equal(check.stdout, `${version}\n`, `Expected check-versions.sh to print only ${version}\\n, got ${JSON.stringify(check.stdout)}`);
});

test("[64.4] Reject any remaining @apso/cli 0.x or 1.x pin under plugins/apso", () => {
  checkNoPre2Pins(ROOT);
});

test("[64.5] Detect a stale required CLI pin in a temporary copy", () => {
  withTempDir("skills64-stale-", (tmp) => {
    copyRelativeFiles(ROOT, tmp, EXPECTED_PIN_FILES);
    const mcpPath = join(tmp, "plugins/apso/.mcp.json");
    const mcpText = readFileSync(mcpPath, "utf8");
    writeFileSync(mcpPath, mcpText.replaceAll(EXPECTED_PIN, "@apso/cli@^1.4"), "utf8");
    assert.ok(readFileSync(mcpPath, "utf8").includes("@apso/cli@^1.4"));

    assert.throws(
      () => checkRequiredPins(tmp),
      (err) => {
        const message = err?.message ?? String(err);
        assert.match(message, /plugins\/apso\/\.mcp\.json/);
        assert.match(message, /@apso\/cli@\^1\.4/);
        return true;
      },
    );
  });
});

test("[64.6] Emit no output from check-cli.sh when apso is on PATH", () => {
  withTempDir("skills64-with-apso-", (tmp) => {
    const withApso = makeWithApsoDir(tmp);
    const result = runSync("sh", ["plugins/apso/hooks/check-cli.sh"], {
      cwd: ROOT,
      env: { ...process.env, PATH: `${withApso}:${process.env.PATH}` },
    });
    assert.equal(result.status, 0, formatOutput(result.stdout, result.stderr));
    assert.equal(result.stdout, "", `Expected empty stdout, got: ${JSON.stringify(result.stdout)}`);
    assert.equal(result.stderr, "", `Expected empty stderr, got: ${JSON.stringify(result.stderr)}`);
  });
});

test("[64.7] Keep minimum CLI version text accurate for schema validate and apso test access", () => {
  const skillsDir = join(ROOT, "plugins/apso/skills");
  const skillNames = readdirSync(skillsDir).sort();
  let matched = 0;
  const problems = [];
  for (const name of skillNames) {
    const rel = `plugins/apso/skills/${name}/SKILL.md`;
    let text;
    try {
      text = readFileSync(join(ROOT, rel), "utf8");
    } catch {
      continue;
    }
    const lines = text.split("\n");
    for (let i = 0; i < lines.length; i += 1) {
      if (lines[i].includes("schema validate --local") && lines[i].includes("npx -y @apso/cli@")) {
        matched += 1;
        if (!/\b0\.50\b/.test(lines[i])) {
          problems.push(`${rel}:${i + 1} lacks 0.50`);
        }
      }
    }
  }
  assert.equal(matched, 15, `Expected 15 validation fallback lines, found ${matched}`);
  assert.deepEqual(problems, []);

  const authText = readFileSync(join(ROOT, "plugins/apso/skills/auth-setup/SKILL.md"), "utf8");
  assert.ok(
    authText.includes("`apso test access` needs `@apso/cli` 0.49.0 or later"),
    "auth-setup/SKILL.md lacks 0.49.0 or later note for apso test access",
  );
});

test("[64.8] Prevent .mcp.json and check-cli.sh from selecting a pre-2.0 @apso/cli package", () => {
  validateJsonFile(ROOT, "plugins/apso/.mcp.json");
  const mcp = JSON.parse(readFileSync(join(ROOT, "plugins/apso/.mcp.json"), "utf8"));
  const args = mcp?.mcpServers?.apso?.args;
  assert.ok(Array.isArray(args) && args.length === 3, `Expected 3-element mcpServers.apso.args, got ${JSON.stringify(args)}`);
  const mcpSpec = args[0];

  const hookSpec = withTempDir("skills64-sec-", (tmp) => {
    const noApso = makeNoApsoDir(tmp);
    const result = runSync("/bin/sh", ["plugins/apso/hooks/check-cli.sh"], {
      cwd: ROOT,
      env: { ...process.env, PATH: noApso },
    });
    assert.equal(result.status, 0, formatOutput(result.stdout, result.stderr));
    const ctx = JSON.parse(result.stdout)?.hookSpecificOutput?.additionalContext ?? "";
    const specs = [...ctx.matchAll(/npx -y (@apso\/cli@[^\s]+)/g)].map((m) => m[1]);
    assert.equal(specs.length, 1, `Expected 1 hook specifier, found ${JSON.stringify(specs)}`);
    return specs[0];
  });

  assert.equal(mcpSpec, EXPECTED_PIN);
  assert.equal(hookSpec, EXPECTED_PIN);
  assert.doesNotMatch(mcpSpec, FORBIDDEN_PIN_RE);
  assert.doesNotMatch(hookSpec, FORBIDDEN_PIN_RE);

  const hookSource = readFileSync(join(ROOT, "plugins/apso/hooks/check-cli.sh"), "utf8");
  assert.doesNotMatch(hookSource, FORBIDDEN_PIN_RE);
});

test("[64.9] Verify npm resolution and field-encryption validation for @apso/cli@^2.1", async () => {
  const nodeMajor = Number.parseInt(process.versions.node.split(".")[0], 10);
  assert.ok(nodeMajor >= 22, `Node.js >= 22 is required for @apso/cli@^2.1, found ${process.versions.node}`);

  const mcp = JSON.parse(readFileSync(join(ROOT, "plugins/apso/.mcp.json"), "utf8"));
  const mcpSpec = mcp?.mcpServers?.apso?.args?.[0];
  assert.equal(mcpSpec, EXPECTED_PIN, `Expected .mcp.json specifier ${EXPECTED_PIN}, got ${JSON.stringify(mcpSpec)}`);

  const rangeRes = runSync(
    "npm",
    ["view", ...NPM_FETCH_ARGS, mcpSpec, "version", "--json"],
    { timeout: NPM_VIEW_TIMEOUT_MS },
  );
  assert.equal(
    rangeRes.status,
    0,
    `npm view ${mcpSpec} version failed\n${formatOutput(rangeRes.stdout, rangeRes.stderr)}`,
  );

  const allRes = runSync(
    "npm",
    ["view", ...NPM_FETCH_ARGS, "@apso/cli", "versions", "--json"],
    { timeout: NPM_VIEW_TIMEOUT_MS },
  );
  assert.equal(
    allRes.status,
    0,
    `npm view @apso/cli versions failed\n${formatOutput(allRes.stdout, allRes.stderr)}`,
  );

  const parsedRange = JSON.parse(rangeRes.stdout);
  const rangeVersions = Array.isArray(parsedRange) ? parsedRange : [parsedRange];
  const parsedAll = JSON.parse(allRes.stdout);
  const allVersions = Array.isArray(parsedAll) ? parsedAll : [parsedAll];
  const twoX = allVersions.filter((v) => /^2\.\d+\.\d+$/.test(v));
  assert.ok(twoX.length > 0, `No stable 2.x versions found in ${JSON.stringify(allVersions)}`);
  const highest = twoX.reduce((best, cur) => (compareSemver(cur, best) > 0 ? cur : best));
  assert.ok(
    rangeVersions.includes(highest),
    `${mcpSpec} matched ${JSON.stringify(rangeVersions)}, highest published 2.x is ${highest}`,
  );

  const invalidFixture = structuredClone(VALID_ENCRYPTION_FIXTURE);
  delete invalidFixture.entities[0].fields[1].encrypted;
  const validJson = JSON.stringify(VALID_ENCRYPTION_FIXTURE, null, 2);
  const invalidJson = JSON.stringify(invalidFixture, null, 2);

  await withTempDirAsync("skills64-cli-", async (tmp) => {
    const validDir = join(tmp, "valid");
    const invalidDir = join(tmp, "invalid");
    mkdirSync(validDir, { recursive: true });
    mkdirSync(invalidDir, { recursive: true });
    writeFileSync(join(validDir, ".apsorc"), `${validJson}\n`, "utf8");
    writeFileSync(join(invalidDir, ".apsorc"), `${invalidJson}\n`, "utf8");

    const validRun = await runBounded("npx", ["-y", mcpSpec, "schema", "validate", "--local"], {
      cwd: validDir,
      timeoutMs: NPX_TIMEOUT_MS,
    });
    assert.equal(validRun.timedOut, false, `Valid schema validate timed out\n${formatOutput(validRun.stdout, validRun.stderr)}`);
    assert.equal(validRun.status, 0, `Valid schema validate exited ${validRun.status}\n${formatOutput(validRun.stdout, validRun.stderr)}`);

    const invalidRun = await runBounded("npx", ["-y", mcpSpec, "schema", "validate", "--local"], {
      cwd: invalidDir,
      timeoutMs: NPX_TIMEOUT_MS,
    });
    assert.equal(invalidRun.timedOut, false, `Invalid schema validate timed out\n${formatOutput(invalidRun.stdout, invalidRun.stderr)}`);
    assert.notEqual(invalidRun.status, 0, `Expected non-zero exit on negative fixture\n${formatOutput(invalidRun.stdout, invalidRun.stderr)}`);
    const invalidOutput = `${invalidRun.stdout}\n${invalidRun.stderr}`;
    assert.match(invalidOutput, /FIELD_ENCRYPTION/);
    assert.match(invalidOutput, /blindIndex requires encrypted: true/);

    const helpRun = await runBounded("npx", ["-y", mcpSpec, "test", "access", "--help"], {
      cwd: validDir,
      timeoutMs: NPX_TIMEOUT_MS,
    });
    assert.equal(helpRun.timedOut, false, `test access --help timed out\n${formatOutput(helpRun.stdout, helpRun.stderr)}`);
    assert.equal(helpRun.status, 0, `test access --help exited ${helpRun.status}\n${formatOutput(helpRun.stdout, helpRun.stderr)}`);

    const mcpClient = createMcpClient(mcpSpec);
    try {
      const init = await mcpClient.request(1, "initialize", {
        protocolVersion: "2024-11-05",
        capabilities: {},
        clientInfo: { name: "skills-64-test", version: "0.1.0" },
      });
      assert.ok(init.result && !init.error, `Bad initialize response: ${JSON.stringify(init)}\nstderr:\n${mcpClient.getStderr()}`);

      mcpClient.send({ jsonrpc: "2.0", method: "notifications/initialized" });

      const list = await mcpClient.request(2, "tools/list", {});
      const tools = list?.result?.tools;
      assert.ok(
        Array.isArray(tools) && tools.some((tool) => tool.name === "validate_schema"),
        `tools/list missing validate_schema: ${JSON.stringify(list)}\nstderr:\n${mcpClient.getStderr()}`,
      );

      const validCall = await mcpClient.request(3, "tools/call", {
        name: "validate_schema",
        arguments: { schema_json: validJson },
      });
      assert.ok(!validCall.error, `MCP valid validate_schema RPC error: ${JSON.stringify(validCall)}\nstderr:\n${mcpClient.getStderr()}`);
      assert.ok(!validCall.result?.isError, `MCP valid validate_schema returned isError: ${JSON.stringify(validCall)}\nstderr:\n${mcpClient.getStderr()}`);
      assert.match(extractTextFromMcpResult(validCall.result), /Validation passed\./);

      const invalidCall = await mcpClient.request(4, "tools/call", {
        name: "validate_schema",
        arguments: { schema_json: invalidJson },
      });
      assert.ok(!invalidCall.error, `MCP invalid validate_schema RPC error: ${JSON.stringify(invalidCall)}\nstderr:\n${mcpClient.getStderr()}`);
      assert.equal(invalidCall.result?.isError, true, `Expected isError: true for negative fixture: ${JSON.stringify(invalidCall)}\nstderr:\n${mcpClient.getStderr()}`);
      const invalidMcpText = extractTextFromMcpResult(invalidCall.result);
      assert.match(invalidMcpText, /FIELD_ENCRYPTION/);
      assert.match(invalidMcpText, /blindIndex requires encrypted: true/);
    } finally {
      await mcpClient.close();
    }
  });
});

test("[64.10] Fail release validation when manifest versions disagree or do not increase", () => {
  withTempDir("skills64-ver-mismatch-", (tmp) => {
    copyRelativeFiles(ROOT, tmp, ["scripts/check-versions.sh", ...MANIFEST_FILES]);
    chmodSync(join(tmp, "scripts/check-versions.sh"), 0o755);
    const pkgPath = join(tmp, "plugins/apso/package.json");
    const pkg = JSON.parse(readFileSync(pkgPath, "utf8"));
    pkg.version = "99.99.99";
    writeFileSync(pkgPath, `${JSON.stringify(pkg, null, 2)}\n`, "utf8");

    const result = runSync("sh", ["scripts/check-versions.sh"], { cwd: tmp });
    assert.equal(result.status, 1, formatOutput(result.stdout, result.stderr));
    assert.match(result.stderr, /::error::/);
    assert.match(result.stderr, /package\.json=99\.99\.99/);
  });

  withTempDir("skills64-ver-unbumped-", (tmp) => {
    copyRelativeFiles(ROOT, tmp, MANIFEST_FILES);
    for (const rel of MANIFEST_FILES) {
      const full = join(tmp, rel);
      const data = JSON.parse(readFileSync(full, "utf8"));
      if (rel === ".claude-plugin/marketplace.json") {
        const entry = data.plugins.find((p) => p.name === "apso");
        entry.version = BASE_VERSION;
      } else {
        data.version = BASE_VERSION;
      }
      writeFileSync(full, `${JSON.stringify(data, null, 2)}\n`, "utf8");
    }

    assert.throws(
      () => checkManifestVersions(tmp, BASE_VERSION),
      (err) => {
        const message = err?.message ?? String(err);
        assert.match(message, /0\.10\.2/);
        return true;
      },
    );
  });
});
