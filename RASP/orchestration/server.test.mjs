import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import http from 'node:http';
import { createApp } from './server.mjs';
import { createHash } from 'node:crypto';
import { spawn } from 'node:child_process';

test('local API validates requests and persists controlled jobs', async () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rasp-web-'));
  const runs = path.join(root, 'runs');
  let child, args;
  const app = createApp({ runs, launch: (a) => { args = a; child = new EventEmitter(); return child; } });
  await new Promise(resolve => app.server.listen(0, '127.0.0.1', resolve));
  const origin = `http://127.0.0.1:${app.server.address().port}`;
  const token = (await (await fetch(`${origin}/api/session`)).json()).token;
  const post = (body, headers = {}) => fetch(`${origin}/api/jobs`, { method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json', 'X-Rasp-Token': token, ...headers }, body: JSON.stringify(body) });
  try {
    assert.throws(() => createApp({ runs }), /EEXIST/);
    assert.equal((await fetch(`${origin}/api/plan`)).status, 200);
    const badHost = await new Promise((resolve, reject) => {
      const request = http.get(`${origin}/api/plan`, { headers: { Host: 'evil.invalid' } }, response => { response.resume(); resolve(response.statusCode); });
      request.on('error', reject);
    });
    assert.equal(badHost, 403);
    assert.equal((await post({ mode: 'run', runId: 'BAD', startStage: 0, endStage: 13 }, { Origin: 'http://evil.invalid' })).status, 403);
    assert.equal((await post({ mode: 'run', runId: 'BAD', startStage: 0, endStage: 13 }, { 'X-Rasp-Token': 'bad' })).status, 403);
    for (const body of [
      { mode: 'run', runId: '../escape', startStage: 0, endStage: 13 },
      { mode: 'run', runId: 'BAD', startStage: 4, endStage: 3 },
      { mode: 'run', runId: 'BAD', startStage: '0', endStage: 13 },
      { mode: 'run', runId: 'BAD', startStage: 0, endStage: 14 },
      { mode: 'run', runId: 'BAD', startStage: 0, endStage: 13, executable: 'anything' }
    ]) assert.equal((await post(body)).status, 400);
    assert.equal((await post({ mode: 'run', runId: 'GOOD', startStage: 0, endStage: 3 })).status, 202);
    assert.deepEqual(args, ['run', 'GOOD', '0', '3']);
    assert.equal((await post({ mode: 'run', runId: 'BUSY', startStage: 0, endStage: 0 })).status, 400);
    await assert.rejects(app.close(), /worker runs/);
    child.emit('close', 1);
    const data = await (await fetch(`${origin}/api/runs/GOOD`)).json();
    assert.equal(data.worker.workerStatus, 'FAILED');
    assert.equal((await post({ mode: 'run', runId: 'GOOD', startStage: 0, endStage: 0 })).status, 400);
    const dir = path.join(runs, 'OLD'); fs.mkdirSync(dir);
    fs.writeFileSync(path.join(dir, 'status.json'), JSON.stringify({ status: 'COMPLETED', stage: 13 }));
    fs.writeFileSync(path.join(dir, 'stage-0-attempt-0.log'), 'x'.repeat(100000));
    const log = await (await fetch(`${origin}/api/runs/OLD/log?stage=0`)).json();
    assert.equal(log.text.length, 65536);
    assert.equal((await fetch(`${origin}/api/runs/OLD/log?stage=../etc`)).status, 400);
    fs.symlinkSync(root, path.join(runs, 'LINK'));
    assert.equal((await fetch(`${origin}/api/runs/LINK`)).status, 400);
    const listing = await (await fetch(`${origin}/api/runs`)).json();
    assert(listing.some(r => r.runId === 'OLD'));
    assert(!listing.some(r => r.runId === 'LINK'));
    assert.equal((await post({ mode: 'resume', runId: 'OLD' })).status, 400);
    fs.writeFileSync(path.join(dir, 'checkpoint-checksums.txt'), 'fixture');
    assert.equal((await post({ mode: 'resume', runId: 'OLD' })).status, 202);
    assert.deepEqual(args, ['resume', 'OLD']);
    child.emit('close', 0);
    assert.equal((await (await fetch(`${origin}/api/runs/OLD`)).json()).worker.workerStatus, 'SUCCEEDED');
    const workspace = path.join(dir, 'workspace');
    fs.mkdirSync(path.join(workspace, 'pipeline'), { recursive: true });
    fs.mkdirSync(path.join(workspace, 'requirements'));
    fs.writeFileSync(path.join(workspace, 'pipeline/pipeline_config.json'), JSON.stringify({ requirementsSources: { primary: 'requirements/requirements.txt' } }));
    const sourceFile = new URL('../requirements/requirements.txt', import.meta.url);
    fs.writeFileSync(path.join(workspace, 'requirements/requirements.txt'), fs.readFileSync(sourceFile));
    const planResponse = await fetch(`${origin}/api/runs/OLD/change-plan`);
    const unchangedPlan = await planResponse.json();
    assert.equal(unchangedPlan.detection.status, 'UNCHANGED');
    assert.deepEqual(unchangedPlan.proposedStages, []);
    assert.equal((await (await fetch(`${origin}/api/runs/OLD/change-plan?release=true`)).json()).proposedStages.length, 14);
    fs.appendFileSync(path.join(workspace, 'requirements/requirements.txt'), '\nDisposable baseline change');
    assert.equal((await (await fetch(`${origin}/api/runs/OLD/change-plan`)).json()).detection.status, 'CHANGED');
    assert.equal((await fetch(`${origin}/api/runs/OLD/change-plan?release=invalid`)).status, 400);
    fs.renameSync(path.join(workspace, 'requirements'), path.join(workspace, 'original-requirements'));
    fs.symlinkSync(path.join(workspace, 'original-requirements'), path.join(workspace, 'requirements'));
    assert.equal((await fetch(`${origin}/api/runs/OLD/change-plan`)).status, 400);
    fs.unlinkSync(path.join(workspace, 'requirements'));
    fs.renameSync(path.join(workspace, 'original-requirements'), path.join(workspace, 'requirements'));
    assert.equal(child.listenerCount('close'), 0);
    fs.mkdirSync(path.join(workspace, 'artifacts/stage12'), { recursive: true });
    fs.mkdirSync(path.join(workspace, 'reports'));
    fs.writeFileSync(path.join(workspace, 'reports/stage12_sil_report.md'), '# SIL fixture');
    fs.writeFileSync(path.join(workspace, 'reports/stage1_private.md'), 'not stage12');
    const gateFile = path.join(workspace, 'artifacts/stage12/stage12_status.json');
    const gate = JSON.stringify({ status: 'WARNING', errors: [], warnings: ['Host qualification only'], metrics: { passed: 27 }, artifacts: ['reports/stage12_sil_report.md'] });
    fs.writeFileSync(gateFile, gate);
    fs.writeFileSync(path.join(dir, 'stage-12-result.json'), JSON.stringify({ stage: 12, status: 'WARNING', attempt: 0, gateSha256: createHash('sha256').update(gate).digest('hex') }));
    const get = async suffix => (await fetch(`${origin}/api/runs/OLD/${suffix}`));
    const evidence = await (await get('stages/12')).json();
    assert.equal(evidence.gate.metrics.passed, 27);
    assert.equal(evidence.output.status, 'WARNING');
    assert.equal(evidence.output.stage, 'SOFTWARE_IN_THE_LOOP_TESTING');
    const outputs = await (await get('outputs')).json();
    assert.equal(outputs.outputs.length, 14);
    assert.equal(outputs.outputs[12].metrics.passed, 27);
    assert.equal(outputs.outputs[0].status, 'NOT_EXECUTED');
    assert(evidence.files.some(file => file.path === 'workspace/reports/stage12_sil_report.md'));
    assert(!evidence.files.some(file => file.path.includes('stage1_private')));
    const download = await fetch(`${origin}${evidence.files[0].url}`);
    assert.equal(download.status, 200);
    assert.match(download.headers.get('content-disposition'), /^attachment/);
    assert.equal((await get('stages/14')).status, 400);
    fs.writeFileSync(path.join(workspace, 'reports/private.md'), 'not stage evidence');
    for (const file of ['workspace/../status.json', 'workspace/reports/private.md', '/etc/passwd']) assert.equal((await get(`evidence?file=${encodeURIComponent(file)}`)).status, 400);
    const review = { runId: 'OLD', stage: 12, gateSha256: evidence.gateSha256, reviewer: 'fixture-operator', note: 'Verified host-only warning' };
    const reviewPost = (body, key = token) => fetch(`${origin}/api/reviews`, { method: 'POST', headers: { Origin: origin, 'Content-Type': 'application/json', 'X-Rasp-Token': key }, body: JSON.stringify(body) });
    assert.equal((await reviewPost(review, 'bad')).status, 403);
    assert.equal((await reviewPost({ ...review, stage: 0 })).status, 400);
    assert.equal((await reviewPost({ ...review, reviewer: '' })).status, 400);
    assert.equal((await reviewPost({ ...review, note: 'x'.repeat(1001) })).status, 400);
    assert.equal((await reviewPost(review)).status, 201);
    assert.equal((await reviewPost(review)).status, 400);
    assert.equal(fs.readFileSync(gateFile, 'utf8'), gate);
    assert.equal((await (await get('stages/12')).json()).review.current, true);
    fs.writeFileSync(gateFile, JSON.stringify({ status: 'WARNING', warnings: ['Changed warning'] }));
    const changedEvidence = await (await get('stages/12')).json();
    assert.equal(changedEvidence.review.current, false);
    assert.equal(changedEvidence.output.status, 'INVALID_EVIDENCE');
    assert.deepEqual(changedEvidence.output.metrics, {});
    assert.equal((await reviewPost(review)).status, 400);
    fs.renameSync(path.join(workspace, 'artifacts'), path.join(workspace, 'original-artifacts'));
    fs.symlinkSync(path.join(workspace, 'original-artifacts'), path.join(workspace, 'artifacts'));
    assert.equal((await get('stages/12')).status, 400);
    fs.unlinkSync(path.join(workspace, 'artifacts'));
    fs.renameSync(path.join(workspace, 'original-artifacts'), path.join(workspace, 'artifacts'));
    fs.writeFileSync(path.join(dir, 'status.json'), JSON.stringify({ status: 'RUNNING', stage: 12 }));
    assert.equal((await (await fetch(`${origin}/api/runs/OLD`)).json()).activity, 'UNKNOWN');
    fs.writeFileSync(path.join(dir, 'lock'), '');
    assert.equal((await (await fetch(`${origin}/api/runs/OLD`)).json()).activity, 'INTERRUPTED');
    const holder = spawn('flock', [path.join(dir, 'lock'), 'sh', '-c', 'echo locked; cat'], { stdio: ['pipe', 'pipe', 'ignore'] });
    await new Promise((resolve, reject) => { holder.stdout.once('data', resolve); holder.once('error', reject); });
    try { assert.equal((await (await fetch(`${origin}/api/runs/OLD`)).json()).activity, 'ACTIVE'); }
    finally { holder.stdin.end(); await new Promise(resolve => holder.once('close', resolve)); }
    assert(!(await (await fetch(`${origin}/api/runs`)).json()).some(run => run.runId.endsWith('-review')));
    await app.close();
    fs.writeFileSync(path.join(runs, '.dashboard-jobs', 'CRASH.json'), JSON.stringify({ runId: 'CRASH', workerStatus: 'RUNNING' }));
    const restarted = createApp({ runs, launch: () => { throw new Error('not used'); } });
    assert.equal(JSON.parse(fs.readFileSync(path.join(runs, '.dashboard-jobs', 'CRASH.json'))).workerStatus, 'INTERRUPTED');
    await new Promise(resolve => restarted.server.listen(0, '127.0.0.1', resolve));
    await restarted.close();
  } finally {
    if (app.isBusy()) child.emit('close', 1);
    if (app.server.listening) await app.close();
    fs.rmSync(root, { recursive: true, force: true });
  }
});
