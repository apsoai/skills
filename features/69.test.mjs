import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
import { createServer } from 'node:http';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const read = p => readFileSync(join(root, p), 'utf8');
const skillPath = 'plugins/apso/skills/api-client/SKILL.md';
const fences = text => [...text.matchAll(/```(\w+)[^\n]*\n([\s\S]*?)```/g)].map(m => ({lang:m[1], code:m[2]}));
test('[69.1] trigger phrases discover the integration skill', () => {
  const fm = read(skillPath).split('---')[1];
  assert.match(fm, /^name: api-client$/m);
  assert.match(fm, /^category: integrations$/m);
  for (const phrase of ['call the Apso API', 'connect frontend to Apso', 'query Apso from a worker', 'use @apso/sdk']) assert.ok(fm.includes(phrase));
});
test('[69.2] documented SDK code sends real CRUD requests and handles errors', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'apso-69-'));
  const requests = [];
  let fail = false;
  const row = {id:42, decision:'pending'};
  const server = createServer(async (req,res) => {
    let raw = ''; for await (const chunk of req) raw += chunk;
    requests.push({method:req.method, url:new URL(req.url, 'http://fixture'), key:req.headers['x-api-key'], dialect:req.headers['x-crud-dialect'], body:raw ? JSON.parse(raw) : undefined});
    res.setHeader('content-type','application/json');
    if (fail) { res.writeHead(403); res.end(JSON.stringify({message:'denied'})); return; }
    if (req.method === 'DELETE') {res.writeHead(204);res.end();return;}
    if (req.method === 'GET' && req.url.includes('?')) {
      res.setHeader('Content-Range','20-20/21');res.end(JSON.stringify([row]));return;
    }
    res.end(JSON.stringify(req.method === 'PUT' ? {...row,decision:'accepted'} : row));
  });
  await new Promise(resolve => server.listen(0,'127.0.0.1',resolve));
  try {
    execFileSync('npm',['install','--prefix',dir,'--ignore-scripts','--no-audit','--no-fund','--fetch-retries=1','--fetch-timeout=30000','@apso/sdk@2.0.0'],{stdio:'pipe',timeout:120000});
    assert.equal(JSON.parse(readFileSync(join(dir,'node_modules/@apso/sdk/package.json'))).version,'2.0.0');
    console.log('SDK proof uses @apso/sdk@2.0.0');
    const sdkBlocks = fences(read(skillPath)).filter(b=>b.code.includes("from '@apso/sdk'"));
    assert.equal(sdkBlocks.length,1,'one complete, executable SDK example');
    writeFileSync(join(dir,'example.mjs'),sdkBlocks[0].code);
    const {runCrud} = await import(pathToFileURL(join(dir,'example.mjs')));
    const baseURL = 'http://127.0.0.1:'+server.address().port;
    const result = await runCrud(baseURL,'fixture-key');
    assert.deepEqual(result.rows,[row]);assert.deepEqual(result.record,row);assert.deepEqual(result.created,row);
    assert.equal(result.updated.decision,'accepted'); assert.equal(result.total,21);
    assert.deepEqual(requests.map(r=>[r.method,r.url.pathname]),[['GET','/WebhookEvents'],['GET','/WebhookEvents/42'],['POST','/WebhookEvents'],['PUT','/WebhookEvents/42'],['DELETE','/WebhookEvents/42']]);
    for(const r of requests) assert.equal(r.key,'fixture-key');
    assert.equal(requests[0].dialect,'postgrest');
    assert.deepEqual(Object.fromEntries(requests[0].url.searchParams),{decision:'eq.pending',limit:'10',offset:'20'});
    assert.deepEqual(requests[2].body,{decision:'pending'});
    assert.deepEqual(requests[3].body,{decision:'accepted'});
    fail = true;
    await assert.rejects(()=>runCrud(baseURL,'fixture-key'),/Apso request failed/);
  } finally {
    server.closeAllConnections(); await new Promise(resolve=>server.close(resolve));
    rmSync(dir,{recursive:true,force:true});
  }
});
test('[69.3] direct service fetch is limited to extension routes', () => {
  const text = read(skillPath);
  assert.match(text,/generated CRUD[\s\S]*@apso\/sdk/);
  assert.match(text,/src\/extensions\//);
  const fetches = fences(text).filter(b=>/\bfetch\s*\(/.test(b.code));
  assert.ok(fetches.length);
  for(const b of fetches) {
    assert.doesNotMatch(b.code,/fetch\([^\n]*WebhookEvents/);
    assert.match(b.code,/\/reports\/pending-events|\/api\/pending-events/);
  }
});
test('[69.4] protocol guidance uses exact generated routes and PostgREST syntax', () => {
  for (const text of [read(skillPath),read('plugins/apso/skills/api-builder/SKILL.md')]) {
    assert.ok(text.includes('/WebhookEvents?decision=eq.pending&limit=10&offset=20'));
    for(const example of fences(text)) assert.doesNotMatch(example.code,/\?(?:page|search|include|sort)=|[?&]decision=pending/);
  }
  assert.match(read(skillPath),/\/webhook-events/);
  assert.match(read(skillPath),/decision=pending/);
  assert.match(read(skillPath),/`page`/);
});
test('[69.5] service credentials stay server-side with authorized browser proxy', () => {
  const text = read(skillPath);
  for(const term of ['APSO_API_KEY','APSO_SERVICE_TOKEN_JWKS_URL','x-api-key','provisioned','API Keys','backend proxy','authenticate','authorization','tenant','Bearer']) assert.ok(text.includes(term),term);
  assert.match(text,/Do not[^\n]*APSO_API_KEY[^\n]*Apso Cloud/);
  const browser = fences(text).find(b=>b.code.includes('// Browser'));
  assert.ok(browser);assert.doesNotMatch(browser.code,/apiKey|x-api-key|APSO_API_KEY/);
  assert.match(browser.code,/\/api\/pending-events/);
});
test('[69.6] discovery links, release metadata and eval coverage are complete', () => {
  for(const name of ['api-builder','custom-endpoints']) {
    const path = 'plugins/apso/skills/'+name+'/SKILL.md';
    assert.ok(read(path).includes('[api-client](../api-client/SKILL.md)'));
    assert.ok(existsSync(join(root,dirname(path),'../api-client/SKILL.md')));
  }
  const paths = ['plugins/apso/.claude-plugin/plugin.json','plugins/apso/.cursor-plugin/plugin.json','plugins/apso/package.json'];
  for(const p of paths) assert.equal(JSON.parse(read(p)).version,'0.12.0');
  assert.equal(JSON.parse(read('.claude-plugin/marketplace.json')).plugins.find(p=>p.name==='apso').version,'0.12.0');
  for(const p of ['README.md','plugins/apso/README.md','plugins/apso/references/architecture/taxonomy.md']) assert.ok(read(p).includes('api-client'));
  const evalRoot = 'plugins/apso/evals/api-client-worker/';
  assert.match(read(evalRoot+'case.yaml'),/add_dirs: \[refs\]/);
  // The prompt asks the agent to write integration.md, so the case must allow Write.
  assert.match(read(evalRoot+'case.yaml'),/allowed_tools: \[[^\]]*\bWrite\b[^\]]*\]/);
  assert.match(read(evalRoot+'graders/skill-fired.md'),/tool: Skill/);
  assert.ok(existsSync(join(root,evalRoot,'refs')));
  assert.match(read(evalRoot+'prompt.md'),/WebhookEvents/);
  assert.match(read(evalRoot+'graders/sdk.md'),/type: regex/);
});
