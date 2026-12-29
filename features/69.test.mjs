// Checks for skills#69: the api-client skill, and no old query syntax in api-builder.
// Run from the repo root: node --test features/69.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const read = (p) => fs.readFileSync(new URL(`../plugins/${p}`, import.meta.url), 'utf8');
const client = read('apso/skills/api-client/SKILL.md');

test('the api-client description has the trigger phrases', () => {
  const description = client.split('\n').find((l) => l.startsWith('description:'));
  for (const phrase of ['call the Apso API', 'connect frontend to Apso', 'query Apso from a worker', 'use @apso/sdk'])
    assert.ok(description.includes(`"${phrase}"`), phrase);
});

test('api-builder and custom-endpoints point to api-client', () => {
  for (const s of ['api-builder', 'custom-endpoints']) assert.match(read(`apso/skills/${s}/SKILL.md`), /`api-client` skill/);
});

test('api-builder teaches PostgREST syntax only', () => {
  for (const p of ['apso', 'apso-directory']) {
    const text = read(`${p}/skills/api-builder/SKILL.md`);
    assert.doesNotMatch(text, /\?(page|sort|include|search)=/);
    assert.match(text, /status=eq\.active/);
  }
});
