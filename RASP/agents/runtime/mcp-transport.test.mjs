import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const sha = text => crypto.createHash('sha256').update(text).digest('hex');
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
function command(program, args, options = {}) {
  const result = spawnSync(program, args, { encoding: 'utf8', ...options });
  assert.equal(result.status, 0, result.stderr || result.stdout);
  return result.stdout;
}
async function until(predicate, description) {
  for (let i = 0; i < 150; i++) {
    const value = predicate();
    if (value) return value;
    await delay(100);
  }
  throw new Error(`Timed out waiting for ${description}`);
}
function makeFixture(t, timeoutSeconds = 5) {
  const base = path.join(repo, 'agents/runtime/.test-fixtures');
  fs.mkdirSync(base, { recursive: true });
  const root = fs.mkdtempSync(path.join(base, 'mcp-'));
  const project = path.join(root, 'project');
  fs.mkdirSync(path.join(project, 'agents/runtime'), { recursive: true });
  fs.mkdirSync(path.join(project, 'pipeline/stage0_project_initialization'), { recursive: true });
  for (const file of ['supervise.sh', 'mcp-transport.mjs', 'rasp_execute_stage.m', 'filter-plugin-warnings.mjs', 'plugin-warning-policy.json']) {
    fs.copyFileSync(path.join(repo, 'agents/runtime', file), path.join(project, 'agents/runtime', file));
  }
  const contracts = read(path.join(repo, 'agents/stage_contracts.json'));
  contracts.executionPolicy.timeoutSeconds = timeoutSeconds;
  fs.writeFileSync(path.join(project, 'agents/stage_contracts.json'), JSON.stringify(contracts));
  fs.writeFileSync(path.join(project, 'pipeline/stage0_project_initialization/validate_stage0.m'), '% mock stage; never executed\n');
  fs.writeFileSync(path.join(project, 'approved.txt'), 'approved\n');
  command('git', ['init', '-q', project]);
  command('git', ['-C', project, 'fetch', '--quiet', '--no-tags', repo, 'HEAD']);
  command('git', ['-C', project, 'reset', '--quiet', '--mixed', 'FETCH_HEAD']);
  const runs = path.join(root, 'runs');
  const env = { ...process.env, RASP_AGENT_RUNS_DIR: runs, RASP_MATLAB_BACKEND: 'mcp', RASP_MCP_SESSION_ID: 'fixture-exclusive', RASP_AGENT_RETRIES: '0', RASP_MATLAB_BIN: '/not-a-MATLAB-executable' };
  delete env.RASP_AGENT_BINDING_FILE;
  const children = [];
  t.after(async () => {
    for (const child of children) if (child.exitCode === null) child.kill('SIGTERM');
    await Promise.all(children.map(child => child.completion));
    fs.rmSync(root, { recursive: true, force: true });
    if (fs.readdirSync(base).length === 0) fs.rmdirSync(base);
  });
  const start = (id, mode = 'run', extraEnv = {}) => {
    const child = spawn('bash', [path.join(project, 'agents/runtime/supervise.sh'), mode, id, '0', '0'], { env: { ...env, ...extraEnv }, stdio: ['ignore', 'pipe', 'pipe'] });
    child.output = '';
    child.stdout.on('data', chunk => { child.output += chunk; });
    child.stderr.on('data', chunk => { child.output += chunk; });
    child.completion = new Promise(resolve => child.on('close', code => resolve(code)));
    children.push(child);
    return child;
  };
  const pending = async id => {
    const active = path.join(runs, id, 'active-mcp.json');
    return until(() => fs.existsSync(active) ? read(active).requestFile : null, 'MCP request');
  };
  const transport = (operation, file, ...args) => spawnSync('node', [path.join(project, 'agents/runtime/mcp-transport.mjs'), operation, file, ...args.map(String)], { encoding: 'utf8' });
  const claim = file => {
    const result = transport('claim', file, env.RASP_MCP_SESSION_ID, process.pid);
    assert.equal(result.status, 0, result.stderr);
    return read(file);
  };
  const finish = (file, exitCode = 0, gate = true) => {
    const request = read(file);
    if (gate) {
      fs.mkdirSync(path.dirname(path.join(request.workspace, request.gate)), { recursive: true });
      fs.writeFileSync(path.join(request.workspace, request.gate), '## Overall Status: PASSED\n');
    }
    const result = transport('complete', file, env.RASP_MCP_SESSION_ID, process.pid, exitCode);
    assert.equal(result.status, 0, result.stderr);
    return read(path.join(path.dirname(file), 'receipt.json'));
  };
  return { root, runs, project, env, start, pending, transport, claim, finish };
}

test('MCP success uses sealed one-use dispatch and verified fresh gate, never batch', async t => {
  const f = makeFixture(t);
  const job = f.start('SUCCESS');
  const file = await f.pending('SUCCESS');
  assert.equal(f.transport('claim', file, 'wrong-session', process.pid).status, 1);
  f.claim(file);
  assert.equal(f.transport('claim', file, f.env.RASP_MCP_SESSION_ID, process.pid).status, 1);
  fs.writeFileSync(path.join(path.dirname(file), 'matlab.log'), 'native diary fixture\n');
  const done = f.finish(file);
  assert.equal(done.gateSha256, sha('## Overall Status: PASSED\n'));
  assert.equal(await job.completion, 0, job.output);
  assert.equal(read(path.join(f.runs, 'SUCCESS/status.json')).status, 'COMPLETED');
  assert.match(fs.readFileSync(path.join(f.runs, 'SUCCESS/stage-0-attempt-0.log'), 'utf8'), /native diary fixture/);
  assert.equal(await f.start('SUCCESS', 'resume', { RASP_MATLAB_BACKEND: 'batch' }).completion, 0);
  assert.equal(f.transport('complete', file, f.env.RASP_MCP_SESSION_ID, process.pid, 0).status, 1);
  assert.equal(fs.readFileSync(path.join(f.project, 'approved.txt'), 'utf8'), 'approved\n');
});

test('MCP failures and missing gates roll back only after verified completion', async t => {
  const f = makeFixture(t);
  for (const [id, code, gate] of [['FAILED', 7, true], ['MISSING', 0, false]]) {
    const job = f.start(id);
    const file = await f.pending(id);
    const request = f.claim(file);
    fs.writeFileSync(path.join(request.workspace, 'approved.txt'), 'mutated\n');
    f.finish(file, code, gate);
    assert.notEqual(await job.completion, 0);
    const result = read(path.join(f.runs, id, 'stage-0-result.json'));
    assert.equal(result.rollback, true);
    assert.equal(result.exitCode, code);
    assert.equal(fs.readFileSync(path.join(request.workspace, 'approved.txt'), 'utf8'), 'approved\n');
  }
});

test('MCP rejects stale request seals, changed entrypoints, and replayed receipts', async t => {
  const f = makeFixture(t, 2);
  const job = f.start('STALE');
  const file = await f.pending('STALE');
  const original = fs.readFileSync(file);
  fs.appendFileSync(file, ' ');
  assert.equal(f.transport('claim', file, f.env.RASP_MCP_SESSION_ID, process.pid).status, 1);
  fs.writeFileSync(file, original);
  const request = read(file);
  const entry = path.join(request.workspace, request.entrypoint);
  fs.appendFileSync(entry, '% tampered\n');
  assert.equal(f.transport('claim', file, f.env.RASP_MCP_SESSION_ID, process.pid).status, 1);
  fs.writeFileSync(entry, '% mock stage; never executed\n');
  f.claim(file);
  const claim = read(path.join(path.dirname(file), 'claim.json'));
  fs.writeFileSync(path.join(path.dirname(file), 'receipt.json'), JSON.stringify({ ...claim, status: 'COMPLETED', completedAt: Date.now(), exitCode: 0, claimSha256: sha(fs.readFileSync(path.join(path.dirname(file), 'claim.json'))), gateSha256: null, requestId: crypto.randomUUID() }));
  assert.notEqual(await job.completion, 0);
  assert.equal(read(path.join(f.runs, 'STALE/status.json')).status, 'UNCERTAIN');
  assert.equal(fs.existsSync(path.join(f.runs, 'STALE/stage-0-before.tar')), true);
  assert.notEqual(await f.start('STALE', 'resume').completion, 0);
  assert.equal(fs.existsSync(path.join(f.runs, 'STALE/active-mcp.json')), true);
});

test('MCP refuses completion when its bound gate bytes changed', async t => {
  const f = makeFixture(t);
  const job = f.start('CHANGEDGATE');
  const file = await f.pending('CHANGEDGATE');
  const request = f.claim(file);
  const directory = path.dirname(file);
  const claimFile = path.join(directory, 'claim.json');
  const claim = read(claimFile);
  const gateFile = path.join(request.workspace, request.gate);
  fs.mkdirSync(path.dirname(gateFile), { recursive: true });
  fs.writeFileSync(gateFile, '## Overall Status: PASSED\nchanged\n');
  fs.writeFileSync(path.join(directory, 'receipt.json'), JSON.stringify({ ...claim, status: 'COMPLETED',
    completedAt: Date.now(), exitCode: 0, claimSha256: sha(fs.readFileSync(claimFile)),
    gateSha256: sha('## Overall Status: PASSED\n') }));
  assert.notEqual(await job.completion, 0);
  assert.equal(read(path.join(f.runs, 'CHANGEDGATE/status.json')).status, 'UNCERTAIN');
  assert.notEqual(await f.start('CHANGEDGATE', 'resume').completion, 0);
  assert.match(fs.readFileSync(gateFile, 'utf8'), /changed/);
});

test('MCP uncertain timeout preserves changes and blocks resume until late quiescent completion', async t => {
  const f = makeFixture(t, 2);
  const job = f.start('TIMEOUT', 'run', { RASP_AGENT_RETRIES: '1' });
  const file = await f.pending('TIMEOUT');
  const request = f.claim(file);
  fs.writeFileSync(path.join(request.workspace, 'approved.txt'), 'possibly-live\n');
  assert.notEqual(await job.completion, 0);
  assert.equal(read(path.join(f.runs, 'TIMEOUT/status.json')).status, 'UNCERTAIN');
  assert.equal(fs.readFileSync(path.join(request.workspace, 'approved.txt'), 'utf8'), 'possibly-live\n');
  assert.equal(fs.existsSync(path.join(f.runs, 'TIMEOUT/stage-0-result.json')), false);
  assert.equal(fs.readdirSync(path.join(f.runs, 'TIMEOUT')).some(name => name.includes('attempt-1')), false);
  assert.notEqual(await f.start('TIMEOUT', 'resume').completion, 0);
  assert.equal(f.transport('claim', file, f.env.RASP_MCP_SESSION_ID, process.pid).status, 1);
  f.finish(file, 1, false);
  const recovery = f.start('TIMEOUT', 'resume');
  const replacement = await until(() => {
    const pointer = path.join(f.runs, 'TIMEOUT/active-mcp.json');
    if (!fs.existsSync(pointer)) return null;
    const active = read(pointer);
    return active.requestFile !== file ? active.requestFile : null;
  }, 'replacement after quiescent recovery');
  assert.equal(fs.readFileSync(path.join(request.workspace, 'approved.txt'), 'utf8'), 'approved\n');
  f.claim(replacement); f.finish(replacement);
  assert.equal(await recovery.completion, 0, recovery.output);
});

test('MCP interrupted supervisor leaves durable active request and cannot resume', async t => {
  const f = makeFixture(t, 2);
  const job = f.start('INTERRUPTED');
  const file = await f.pending('INTERRUPTED');
  const request = f.claim(file);
  fs.writeFileSync(path.join(request.workspace, 'approved.txt'), 'running\n');
  job.kill('SIGTERM');
  assert.notEqual(await job.completion, 0);
  assert.notEqual(await f.start('INTERRUPTED', 'resume').completion, 0);
  assert.equal(fs.readFileSync(path.join(request.workspace, 'approved.txt'), 'utf8'), 'running\n');
  assert.equal(fs.existsSync(path.join(f.runs, 'INTERRUPTED/stage-0-before.tar')), true);
});

test('MCP cancellation revokes requests without claiming MATLAB stopped', async t => {
  const f = makeFixture(t);
  const job = f.start('CANCELLED');
  const file = await f.pending('CANCELLED');
  assert.equal(f.transport('cancel', path.join(f.runs, 'CANCELLED')).status, 0);
  assert.notEqual(await job.completion, 0);
  assert.equal(f.transport('claim', file, f.env.RASP_MCP_SESSION_ID, process.pid).status, 1);
  assert.equal(read(path.join(f.runs, 'CANCELLED/status.json')).status, 'UNCERTAIN');
  assert.notEqual(await f.start('CANCELLED', 'resume').completion, 0);
  assert.equal(fs.existsSync(path.join(f.runs, 'CANCELLED/stage-0-result.json')), false);
});

test('MCP refuses missing admission identity before creating a run', async t => {
  const f = makeFixture(t);
  const job = f.start('NOSESSION', 'run', { RASP_MCP_SESSION_ID: '' });
  assert.equal(await job.completion, 2);
  assert.equal(fs.existsSync(path.join(f.runs, 'NOSESSION')), false);
});
