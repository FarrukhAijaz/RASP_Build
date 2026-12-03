import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { createApp } from './server.mjs';
import { fingerprintPlan } from './source-binding.mjs';
const project = fileURLToPath(new URL('..', import.meta.url));

test('approved plans reject stale inputs and replay, derive full scope and persist immutable approval', async () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rasp-plan-'));
  const repo = path.join(root, 'source'), runs = path.join(root, 'runs');
  const workspace = path.join(runs, 'BASE', 'workspace');
  const source = 'approved requirement source\n';
  const sourceHash = createHash('sha256').update(source).digest('hex');
  const config = { requirementsSources: { primary: 'requirements/requirements.txt' } };
  for (const base of [repo, workspace]) {
    fs.mkdirSync(path.join(base, 'requirements'), { recursive: true });
    fs.mkdirSync(path.join(base, 'pipeline'));
    fs.writeFileSync(path.join(base, 'requirements/requirements.txt'), source);
    fs.writeFileSync(path.join(base, 'pipeline/pipeline_config.json'), JSON.stringify(config));
    fs.writeFileSync(path.join(base, 'requirements/requirements.json'), '[]');
    fs.writeFileSync(path.join(base, 'requirements/requirements_baseline.json'), JSON.stringify({ sourceHash, requirements: [] }));
  }
  fs.mkdirSync(path.join(repo, 'agents'));
  fs.copyFileSync(path.join(project, 'agents/stage_contracts.json'), path.join(repo, 'agents/stage_contracts.json'));
  const contracts = JSON.parse(fs.readFileSync(path.join(repo, 'agents/stage_contracts.json')));
  for (const contract of contracts.stages.filter(item => item.id <= 3)) {
    const bytes = contract.gateKind === 'report' ? '## Overall Status: PASSED\n' : JSON.stringify({ status: 'PASSED', errors: [] });
    const file = path.join(workspace, contract.gate);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, bytes);
    fs.writeFileSync(path.join(runs, 'BASE', `stage-${contract.id}-result.json`), JSON.stringify({ status: 'PASSED', gateSha256: createHash('sha256').update(bytes).digest('hex'), attempt: 0 }));
  }
  execFileSync('git', ['-C', repo, 'init', '-q']);
  execFileSync('git', ['-C', repo, 'fetch', '--quiet', '--no-tags', project, 'HEAD']);
  execFileSync('git', ['-C', repo, 'reset', '--quiet', '--mixed', 'FETCH_HEAD']);
  let launched = [], child, spawnFailure = false;
  const app = createApp({ repo, runs, launch: (args, output, bindingFile) => {
    launched.push({ args, bindingFile });
    if (spawnFailure) throw new Error('Fake launch failure');
    child = new EventEmitter(); return child;
  } });
  await new Promise(resolve => app.server.listen(0, '127.0.0.1', resolve));
  const origin = `http://127.0.0.1:${app.server.address().port}`;
  const token = (await (await fetch(`${origin}/api/session`)).json()).token;
  const post = (route, body, overrides = {}) => fetch(`${origin}${route}`, { method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json', 'X-Rasp-Token': token, ...overrides }, body: JSON.stringify(body) });
  const freeze = async () => {
    const response = await post('/api/execution-plans', { baselineRunId: 'BASE', release: true });
    assert.equal(response.status, 201, JSON.stringify(await response.clone().json()));
    return response.json();
  };
  const submission = (plan, runId) => ({ mode: 'run', runId, planId: plan.planId, planFingerprint: plan.planFingerprint, approval: { decision: 'EXECUTE_ISOLATED_ONLY', reviewer: 'test operator', note: 'Execution only' } });
  try {
    assert.equal((await post('/api/execution-plans', { baselineRunId: 'BASE', release: true }, { 'X-Rasp-Token': 'invalid' })).status, 403);
    assert.equal((await post('/api/execution-plans', { baselineRunId: 'BASE', release: false })).status, 409);
    const resultFile = path.join(runs, 'BASE', 'stage-3-result.json');
    const resultBytes = fs.readFileSync(resultFile);
    fs.unlinkSync(resultFile);
    assert.equal((await post('/api/execution-plans', { baselineRunId: 'BASE', release: true })).status, 400);
    fs.writeFileSync(resultFile, JSON.stringify({ status: 'FAILED' }));
    assert.equal((await post('/api/execution-plans', { baselineRunId: 'BASE', release: true })).status, 400);
    fs.writeFileSync(resultFile, resultBytes);
    const baselineFile = path.join(workspace, 'requirements/requirements_baseline.json');
    const baselineBytes = fs.readFileSync(baselineFile);
    fs.writeFileSync(baselineFile, JSON.stringify({ sourceHash, requirements: [{ id: 'invented', contentHash: 'a'.repeat(64) }] }));
    assert.equal((await post('/api/execution-plans', { baselineRunId: 'BASE', release: true })).status, 400);
    fs.writeFileSync(baselineFile, baselineBytes);
    const staleGate = await freeze();
    fs.writeFileSync(resultFile, JSON.stringify({ status: 'FAILED' }));
    assert.equal((await post('/api/jobs', submission(staleGate, 'GATESTALE'))).status, 409);
    fs.writeFileSync(resultFile, resultBytes);
    const stale = await freeze();
    fs.appendFileSync(path.join(repo, 'requirements/requirements.txt'), 'mutated');
    assert.equal((await post('/api/jobs', submission(stale, 'STALE'))).status, 409);
    assert.equal(launched.length, 0);
    fs.writeFileSync(path.join(repo, 'requirements/requirements.txt'), source);
    const plan = await freeze();
    assert.equal((await post('/api/jobs', { ...submission(plan, 'RANGE'), startStage: 4 })).status, 400);
    assert.equal((await post('/api/jobs', { ...submission(plan, 'BAD'), planFingerprint: '0'.repeat(64) })).status, 409);
    assert.equal((await post('/api/jobs', submission(plan, 'BOUND'))).status, 202);
    assert.deepEqual(launched[0].args, ['run', 'BOUND', '0', '13']);
    const binding = JSON.parse(fs.readFileSync(launched[0].bindingFile));
    assert.equal(fingerprintPlan(binding.planPayload), plan.planFingerprint);
    assert.equal(binding.approval.decision, 'EXECUTE_ISOLATED_ONLY');
    assert.equal(binding.comparisonBaseline.sourceHash, sourceHash);
    assert.equal(fs.statSync(launched[0].bindingFile).mode & 0o777, 0o400);
    child.emit('close', 0);
    assert.equal((await post('/api/jobs', submission(plan, 'REPLAY'))).status, 409);
    const baselineStale = await freeze();
    fs.writeFileSync(path.join(workspace, 'requirements/requirements.json'), '[{"RequirementID":"changed"}]');
    assert.equal((await post('/api/jobs', submission(baselineStale, 'BASESTALE'))).status, 409);
    fs.writeFileSync(path.join(workspace, 'requirements/requirements.json'), '[]');
    const fail = await freeze(); spawnFailure = true;
    assert.equal((await post('/api/jobs', submission(fail, 'SPAWNFAIL'))).status, 400);
    assert.equal((await post('/api/jobs', submission(fail, 'SPAWNREPLAY'))).status, 409);
    assert.equal((await (await fetch(`${origin}/api/runs/BASE/fresh-impact`)).json()).status, 'BLOCKED');
    assert.equal((await (await fetch(`${origin}/api/runs`)).json()).some(item => item.runId.includes('dashboard-plans')), false);
  } finally { if (child) child.emit('close', 1); await app.close(); fs.rmSync(root, { recursive: true, force: true }); }
});
