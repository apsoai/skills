// Acceptance tests for features/47.feature. Each test runs one scenario check
// in features/47.test.sh. Run from the repo root: node --test features/47.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(new URL("./47.test.sh", import.meta.url));

function check(id) {
  const result = spawnSync("sh", [script, id], { encoding: "utf8" });
  const output = `${result.stdout}${result.stderr}`;
  assert.equal(result.status, 0, output);
  assert.ok(result.stdout.split("\n").some((line) => line.startsWith(`ok   ${id} `)), output);
}

test("[47.1] Include each eval case's prompt and graders in the packed tarball", () => check("47.1"));
test("[47.2] Keep the skills and references folders in the packed tarball", () => check("47.2"));
test("[47.3] Leave each eval case's refs symlink out of the packed tarball", () => check("47.3"));
test("[47.4] Leave local eval results out of the packed tarball", () => check("47.4"));
test("[47.5] The plugin version is the same in every manifest", () => check("47.5"));
test("[47.6] Fail the version check when the version files disagree", () => check("47.6"));
test("[47.7] Fail the version check when only the Cursor manifest disagrees", () => check("47.7"));
test("[47.8] Fail the version check when all manifests share a version that is not X.Y.Z", () => check("47.8"));
