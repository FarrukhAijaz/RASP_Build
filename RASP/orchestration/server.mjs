import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { randomBytes, createHash } from 'node:crypto';
import { spawn, spawnSync } from 'node:child_process';
import { stageOutput } from './stage-output.mjs';
import { requirementsChangePlan } from './change-plan.mjs';
import { captureSourceManifest, fingerprintPlan } from './source-binding.mjs';
import { buildFreshImpact, impactArtifacts } from './fresh-impact.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
export function createApp({ repo = path.resolve(here, '..'), runs = path.resolve(repo, '../RASP_agent_runs'), launch } = {}) {
  fs.mkdirSync(runs, { recursive: true });
  runs = fs.realpathSync(runs);
  const metadata = path.join(runs, '.dashboard-jobs');
  fs.mkdirSync(metadata, { recursive: true });
  if (fs.lstatSync(metadata).isSymbolicLink()) throw new Error('Metadata symlinks are not allowed');
  const lock = path.join(metadata, 'server.lock');
  // Exclusive startup lock. A crashed server's lock needs explicit operator review/removal.
  const fd = fs.openSync(lock, 'wx', 0o600);
  fs.writeSync(fd, `${process.pid}\n`);
  const token = randomBytes(32).toString('hex');
  const contracts = JSON.parse(fs.readFileSync(path.join(repo, 'agents/stage_contracts.json'), 'utf8'));
  let active = null;
  const validId = id => typeof id === 'string' && /^[A-Za-z0-9_-]{1,80}$/.test(id);
  const safe = (base, name) => {
    const target = path.resolve(base, name);
    const relative = path.relative(base, target);
    if (relative.startsWith('..') || path.isAbsolute(relative)) throw new Error('Invalid path');
    let current = base;
    for (const part of relative.split(path.sep).filter(Boolean)) {
      current = path.join(current, part);
      try { if (fs.lstatSync(current).isSymbolicLink()) throw new Error('Symlinks are not allowed'); }
      catch (err) { if (err.code !== 'ENOENT') throw err; }
    }
    return target;
  };
  const runPath = id => { if (!validId(id)) throw new Error('Invalid run ID'); return safe(runs, id); };
  const read = file => {
    if (!fs.existsSync(file)) return null;
    if (!fs.lstatSync(file).isFile() || fs.lstatSync(file).size > 1048576) throw new Error('Invalid or oversized metadata');
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  };
  const save = (id, value) => {
    const dest = safe(metadata, `${id}.json`);
    const temporary = safe(metadata, `${id}.json.tmp`);
    fs.writeFileSync(temporary, JSON.stringify(value, null, 2), { mode: 0o600 });
    fs.renameSync(`${dest}.tmp`, dest);
  };
  for (const name of fs.readdirSync(metadata).filter(n => n.endsWith('.json'))) {
    const job = read(safe(metadata, name));
    if (job?.workerStatus === 'RUNNING') save(job.runId, { ...job, workerStatus: 'INTERRUPTED', finishedAt: new Date().toISOString() });
  }
  function detail(id) {
    const dir = runPath(id);
    const stages = [];
    for (let i = 0; i <= 13; i++) {
      const result = read(safe(dir, `stage-${i}-result.json`));
      if (result) stages.push(result);
    }
    const status = read(safe(dir, 'status.json'));
    let activity = 'NOT_RUNNING';
    if (['RUNNING', 'PREPARING'].includes(status?.status)) {
      const lockPath = safe(dir, 'lock');
      if (!fs.existsSync(lockPath)) activity = 'UNKNOWN';
      else {
        const lockFd = fs.openSync(lockPath, 'r');
        try {
          const probe = spawnSync('flock', ['-n', '3'], { stdio: ['ignore', 'ignore', 'ignore', lockFd], timeout: 1000 });
          activity = probe.status === 0 ? 'INTERRUPTED' : probe.status === 1 ? 'ACTIVE' : 'UNKNOWN';
        } finally { fs.closeSync(lockFd); }
      }
    }
    return { runId: id, status, activity, request: read(safe(dir, 'request.json')), worker: read(safe(metadata, `${id}.json`)), stages };
  }
  function list() {
    const ids = new Set(fs.readdirSync(runs).filter(validId));
    for (const name of fs.readdirSync(metadata).filter(n => n.endsWith('.json') && !n.endsWith('-review.json'))) ids.add(name.slice(0, -5));
    return [...ids].sort().map(id => { try { return detail(id); } catch { return null; } }).filter(Boolean);
  }
  const worker = launch || ((args, output, bindingFile) => {
    const env = { ...process.env, RASP_AGENT_RUNS_DIR: runs, RASP_AGENT_RETRIES: '0' };
    delete env.RASP_AGENT_BINDING_FILE;
    if (bindingFile) env.RASP_AGENT_BINDING_FILE = bindingFile;
    return spawn('bash', [path.join(repo, 'agents/runtime/supervise.sh'), ...args], {
      cwd: repo, env, stdio: ['ignore', output, output]
    });
  });
  function start(input, bindingFile, binding) {
    if (!input || !validId(input.runId) || !['run', 'resume'].includes(input.mode)) throw new Error('Invalid job request');
    if (active) throw new Error('A job is already running');
    const dir = runPath(input.runId);
    const previous = read(safe(metadata, `${input.runId}.json`));
    if (input.mode === 'run') {
      if (!Number.isInteger(input.startStage) || !Number.isInteger(input.endStage) || input.startStage < 0 || input.endStage > 13 || input.startStage > input.endStage) throw new Error('Invalid stage range');
      if (fs.existsSync(dir) || previous) throw new Error('Run ID already exists');
    } else {
      const status = read(safe(dir, 'status.json'));
      if (!fs.existsSync(safe(dir, 'checkpoint-checksums.txt')) || !status || ['FAILED', 'BLOCKED', 'PREPARING'].includes(status.status)) throw new Error('Run cannot be resumed; review evidence and create a new run');
      if (previous?.workerStatus === 'RUNNING') throw new Error('Worker already running');
      if (['RUNNING', 'PREPARING'].includes(status.status) && detail(input.runId).activity !== 'INTERRUPTED') throw new Error('Run activity must be confirmed inactive before resuming');
    }
    const job = { runId: input.runId, mode: input.mode, workerStatus: 'RUNNING', startedAt: new Date().toISOString(), ...(binding ? { planId: binding.planId, planFingerprint: binding.planFingerprint, approval: binding.approval, bindingFile } : {}) };
    save(input.runId, job);
    const outputPath = safe(metadata, `${input.runId}.log`);
    const output = fs.openSync(outputPath, 'a', 0o600);
    const args = input.mode === 'run' ? ['run', input.runId, String(input.startStage), String(input.endStage)] : ['resume', input.runId];
    let child;
    try { child = worker(args, output, bindingFile); } catch (err) { fs.closeSync(output); save(input.runId, { ...job, workerStatus: 'FAILED', reason: err.message }); throw err; }
    fs.closeSync(output);
    active = child;
    let finished = false;
    const finish = (code, error) => {
      if (finished) return;
      finished = true; active = null;
      save(input.runId, { ...job, workerStatus: code === 0 && !error ? 'SUCCEEDED' : 'FAILED', exitCode: code, reason: error?.message, finishedAt: new Date().toISOString() });
    };
    child.once('error', err => finish(null, err));
    child.once('close', code => finish(code));
    return job;
  }
  function stageEvidence(id, stage) {
    const contract = contracts.stages.find(item => item.id === stage);
    if (!contract) throw new Error('Invalid stage');
    const dir = runPath(id);
    const workspace = safe(dir, 'workspace');
    const gateFile = safe(workspace, contract.gate);
    let gate = null, gateSha256 = null;
    if (fs.existsSync(gateFile)) {
      if (!fs.lstatSync(gateFile).isFile() || fs.statSync(gateFile).size > 1048576) throw new Error('Invalid gate');
      const bytes = fs.readFileSync(gateFile);
      gateSha256 = createHash('sha256').update(bytes).digest('hex');
      gate = contract.gateKind === 'json' ? JSON.parse(bytes.toString('utf8')) : { report: bytes.toString('utf8') };
    }
    const result = read(safe(dir, `stage-${stage}-result.json`));
    const files = [];
    const reports = safe(workspace, 'reports');
    if (fs.existsSync(reports)) {
      for (const name of fs.readdirSync(reports).filter(name => new RegExp(`^stage${stage}(?:_|\\\\.)`).test(name)).slice(0, 60)) {
        const file = safe(reports, name);
        if (fs.lstatSync(file).isFile() && /\.(md|html|pdf|json|csv|xlsx)$/.test(name)) files.push(`workspace/reports/${name}`);
      }
    }
    if (gate) files.push(`workspace/${contract.gate}`);
    for (const artifact of (Array.isArray(gate?.artifacts) ? gate.artifacts : []).slice(0, 100)) {
      if (typeof artifact !== 'string' || !/^(reports\/|artifacts\/stage\d+\/|tests\/test_results\/)/.test(artifact) || !/\.(md|html|pdf|json|csv|xlsx|log|mldatx)$/.test(artifact)) continue;
      const file = safe(workspace, artifact);
      if (fs.existsSync(file) && fs.lstatSync(file).isFile()) files.push(`workspace/${artifact}`);
    }
    if (stage === 13) {
      const publication = safe(dir, 'publication');
      if (fs.existsSync(publication)) for (const name of fs.readdirSync(publication).filter(name => /^[A-Za-z0-9_.-]+\.(tar\.gz|sha256)$/.test(name)).slice(0, 20)) {
        if (fs.lstatSync(safe(publication, name)).isFile()) files.push(`publication/${name}`);
      }
    }
    const review = read(safe(metadata, `${id}-stage-${stage}-review.json`));
    const evidence = { runId: id, stage, agent: contract.agent, executed: Boolean(result), result, gate, gateSha256, review: review ? { ...review, current: review.gateSha256 === gateSha256 } : null, files: [...new Set(files)].map(file => ({ path: file, url: `/api/runs/${id}/evidence?file=${encodeURIComponent(file)}` })) };
    return { ...evidence, output: stageOutput(evidence) };
  }
  function changePlan(id, release) {
    const workspace = safe(runPath(id), 'workspace');
    const config = read(safe(repo, 'pipeline/pipeline_config.json'));
    const baselineConfig = read(safe(workspace, 'pipeline/pipeline_config.json'));
    const sourcePath = config?.requirementsSources?.primary;
    const baselineSourcePath = baselineConfig?.requirementsSources?.primary ?? null;
    const sourceBytes = (base, name) => {
      if (typeof name !== 'string' || name.length > 200 || !/^requirements\/[A-Za-z0-9_./-]+\.txt$/.test(name) || name.split('/').some(part => !part || part === '.' || part === '..')) throw new Error('Unsupported configured requirements source');
      const file = safe(base, name);
      if (!fs.existsSync(file)) return null;
      if (!fs.statSync(file).isFile() || fs.statSync(file).size > 1048576) throw new Error('Invalid or oversized requirements source');
      return fs.readFileSync(file);
    };
    const requirements = read(safe(workspace, 'requirements/requirements.json')) || [];
    if (!Array.isArray(requirements)) throw new Error('Invalid baseline requirement inventory');
    return requirementsChangePlan({ runId: id, sourcePath, baselineSourcePath, currentSource: sourceBytes(repo, sourcePath), baselineSource: baselineSourcePath ? sourceBytes(workspace, baselineSourcePath) : null, release, requirements, modelSpec: read(safe(workspace, 'model/spec/model_spec.json')) || {}, testMapping: read(safe(workspace, 'artifacts/stage8/test_requirement_mapping.json')) || {} });
  }
  function freshImpact(id) {
    const dir = runPath(id), workspace = safe(dir, 'workspace');
    try {
      const digest = file => createHash('sha256').update(fs.readFileSync(file)).digest('hex');
      const binding = read(safe(dir, 'execution-binding.json'));
      const comparisonBaseline = read(safe(dir, 'impact-baseline.json'));
      const provenance = read(safe(dir, 'fresh-impact-provenance.json'));
      if (!binding || !comparisonBaseline || !provenance) return buildFreshImpact({ runId: id });
      const checksumFile = safe(dir, 'fresh-impact.sha256');
      if (!fs.statSync(checksumFile).isFile() || fs.statSync(checksumFile).size > 4096) throw new Error('Invalid fresh impact receipt checksum');
      const receiptSha256 = fs.readFileSync(checksumFile, 'utf8').match(/^([a-f0-9]{64}) [ *][^\r\n]+\n?$/)?.[1];
      if (!receiptSha256 || receiptSha256 !== digest(safe(dir, 'fresh-impact-provenance.json'))) throw new Error('Fresh impact receipt checksum mismatch');
      const values = impactArtifacts.map(file => read(safe(workspace, file)));
      const artifactDigests = Object.fromEntries(impactArtifacts.map(file => [file, digest(safe(workspace, file))]));
      return buildFreshImpact({ runId: id, binding, comparisonBaseline, provenance, manifest: values[0], requirements: values[1], impact: values[2], newBaseline: values[3], artifactDigests, stageEvidence: [0, 1, 2, 3].map(stage => stageEvidence(id, stage)), bindingSha256: digest(safe(dir, 'execution-binding.json')), impactBaselineSha256: digest(safe(dir, 'impact-baseline.json')) });
    } catch (error) { return { schemaVersion: '1.0.0', runId: id, status: 'BLOCKED', resolved: false, changedIds: null, fullRegressionRequired: true, errors: [`Fresh impact evidence unavailable: ${error.message}`] }; }
  }
  const conflict = message => Object.assign(new Error(message), { statusCode: 409 });
  const plans = path.join(runs, '.dashboard-plans');
  function planDirectory() {
    const relative = path.relative(fs.realpathSync(repo), plans);
    if (!relative.startsWith(`..${path.sep}`) && !path.isAbsolute(relative)) throw new Error('Execution plans must be stored outside the source repository');
    for (const name of ['', 'bindings', 'consumed']) {
      const dir = safe(runs, path.join('.dashboard-plans', name));
      fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    }
    return plans;
  }
  function immutable(file, value) {
    const handle = fs.openSync(file, 'wx', 0o600);
    try { fs.writeFileSync(handle, JSON.stringify(value, null, 2)); fs.fsyncSync(handle); fs.fchmodSync(handle, 0o400); }
    finally { fs.closeSync(handle); }
  }
  function baselineBinding(id, detection) {
    const workspace = safe(runPath(id), 'workspace');
    const names = [...new Set(['pipeline/pipeline_config.json', detection.baselineSourcePath, 'requirements/requirements.json', 'requirements/requirements_baseline.json', 'model/spec/model_spec.json', 'artifacts/stage8/test_requirement_mapping.json'].filter(Boolean))].sort();
    const inputs = names.map(name => {
      const file = safe(workspace, name);
      if (!fs.existsSync(file)) return { path: name, sha256: null, mode: null };
      const stat = fs.statSync(file);
      if (!stat.isFile() || stat.size > 1048576) throw new Error('Invalid or oversized baseline input');
      return { path: name, sha256: createHash('sha256').update(fs.readFileSync(file)).digest('hex'), mode: stat.mode & 0o777 };
    });
    const baseline = read(safe(workspace, 'requirements/requirements_baseline.json'));
    let comparisonBaseline;
    if (baseline) {
      if ([0, 1, 2, 3].some(stage => stageEvidence(id, stage).output.evidence.integrity !== 'VERIFIED')) throw new Error('Selected comparison baseline requires accepted executed native Stages 0–3');
      const inventory = read(safe(workspace, 'requirements/requirements.json'));
      if (!Array.isArray(inventory) || inventory.some(item => typeof item?.RequirementID !== 'string' || typeof item.Title !== 'string' || typeof item.Description !== 'string')) throw new Error('Invalid selected native requirement inventory');
      const expected = inventory.map(item => ({ id: item.RequirementID, contentHash: createHash('sha256').update(`${item.Title}|${item.Description}`, 'utf8').digest('hex') })).sort((a, b) => a.id.localeCompare(b.id));
      if (!/^[a-f0-9]{64}$/.test(baseline.sourceHash) || !Array.isArray(baseline.requirements) || baseline.requirements.some(item => !item || typeof item.id !== 'string' || !/^[a-f0-9]{64}$/.test(item.contentHash))) throw new Error('Invalid selected comparison baseline');
      if (baseline.sourceHash !== detection.baselineHash || new Set(baseline.requirements.map(item => item.id)).size !== baseline.requirements.length) throw new Error('Selected comparison baseline does not match its source snapshot');
      const actual = baseline.requirements.map(({ id: requirementId, contentHash }) => ({ id: requirementId, contentHash })).sort((a, b) => a.id.localeCompare(b.id));
      if (new Set(expected.map(item => item.id)).size !== expected.length || fingerprintPlan(actual) !== fingerprintPlan(expected)) throw new Error('Selected comparison baseline does not match its native requirement inventory');
      comparisonBaseline = { sourceHash: baseline.sourceHash, requirements: baseline.requirements, sha256: inputs.find(item => item.path === 'requirements/requirements_baseline.json').sha256, sourceEvidence: detection };
    }
    return { baselineInputs: inputs, baselineDigest: fingerprintPlan(inputs), ...(comparisonBaseline ? { comparisonBaseline } : {}) };
  }
  function issuePlan(input) {
    if (!input || typeof input !== 'object' || Array.isArray(input) || Object.keys(input).some(key => !['baselineRunId', 'release'].includes(key)) || !validId(input.baselineRunId) || typeof input.release !== 'boolean') throw new Error('Invalid execution plan request');
    planDirectory();
    const sourceSnapshot = captureSourceManifest(repo);
    const advisory = changePlan(input.baselineRunId, input.release);
    if (advisory.scope === 'BLOCKED' || advisory.proposedStages.length !== 14) throw conflict('Plan is blocked or has no source change; review inputs or request a release regression');
    const baseline = baselineBinding(input.baselineRunId, advisory.detection);
    if (fingerprintPlan(captureSourceManifest(repo)) !== fingerprintPlan(sourceSnapshot) || fingerprintPlan(baselineBinding(input.baselineRunId, advisory.detection)) !== fingerprintPlan(baseline)) throw conflict('Inputs changed while creating the plan; request a new plan');
    const planId = randomBytes(24).toString('hex');
    const payload = { ...advisory, ...baseline, planId, sourceSnapshot, createdAt: new Date().toISOString(), approvalBoundary: 'EXECUTE_ISOLATED_ONLY' };
    const planFingerprint = fingerprintPlan(payload);
    immutable(safe(plans, `${planId}.json`), { payload, planFingerprint });
    const { entries, ...summary } = sourceSnapshot;
    return { planId, planFingerprint, baselineRunId: payload.baselineRunId, release: payload.release, proposedStages: payload.proposedStages, sourceSnapshot: { ...summary, entryCount: entries.length }, baselineDigest: payload.baselineDigest, detection: payload.detection, approvalBoundary: payload.approvalBoundary };
  }
  function startApproved(input) {
    if (!input || typeof input !== 'object' || Array.isArray(input) || Object.keys(input).some(key => !['mode', 'runId', 'planId', 'planFingerprint', 'approval'].includes(key)) || input.mode !== 'run' || !validId(input.runId) || !/^[a-f0-9]{48}$/.test(input.planId) || !/^[a-f0-9]{64}$/.test(input.planFingerprint)) throw new Error('Invalid approved job request; client stage ranges are not allowed');
    const approval = input.approval;
    if (!approval || typeof approval !== 'object' || Array.isArray(approval) || Object.keys(approval).some(key => !['decision', 'reviewer', 'note'].includes(key)) || approval.decision !== 'EXECUTE_ISOLATED_ONLY' || typeof approval.reviewer !== 'string' || !approval.reviewer.trim() || approval.reviewer.length > 80 || (approval.note !== undefined && (typeof approval.note !== 'string' || approval.note.length > 1000))) throw new Error('Invalid execution-only approval');
    planDirectory();
    if (active) throw conflict('A job is already running');
    if (fs.existsSync(runPath(input.runId)) || fs.existsSync(safe(metadata, `${input.runId}.json`))) throw conflict('Run ID already exists');
    const consumed = safe(plans, `consumed/${input.planId}.json`);
    if (fs.existsSync(consumed)) throw conflict('Execution plan already consumed; request a new plan');
    const file = safe(plans, `${input.planId}.json`);
    if (!fs.existsSync(file)) throw conflict('Execution plan unavailable; request a new plan');
    if (!fs.statSync(file).isFile() || fs.statSync(file).size > 67108864) throw new Error('Invalid execution plan record');
    const record = JSON.parse(fs.readFileSync(file, 'utf8'));
    const payload = record.payload;
    if (!payload || payload.planId !== input.planId || record.planFingerprint !== input.planFingerprint || fingerprintPlan(payload) !== input.planFingerprint) throw conflict('Execution plan fingerprint mismatch; request a new plan');
    try {
      const advisory = changePlan(payload.baselineRunId, payload.release);
      const baseline = baselineBinding(payload.baselineRunId, advisory.detection);
      if (fingerprintPlan(captureSourceManifest(repo)) !== fingerprintPlan(payload.sourceSnapshot) || fingerprintPlan(advisory.detection) !== fingerprintPlan(payload.detection) || baseline.baselineDigest !== payload.baselineDigest || fingerprintPlan(baseline.comparisonBaseline ?? null) !== fingerprintPlan(payload.comparisonBaseline ?? null)) throw conflict('Execution plan is stale; request a new plan');
    } catch (err) { throw err.statusCode === 409 ? err : conflict(`Execution plan inputs are unavailable or stale: ${err.message}`); }
    const binding = { schemaVersion: '1.0.0', planPayload: payload, planId: payload.planId, planFingerprint: input.planFingerprint, baselineRunId: payload.baselineRunId, release: payload.release, sourceSnapshot: payload.sourceSnapshot, baselineDigest: payload.baselineDigest, baselineInputs: payload.baselineInputs, approval: { decision: approval.decision, reviewer: approval.reviewer.trim(), note: approval.note || '', approvedAt: new Date().toISOString() }, proposedStages: Array.from({ length: 14 }, (_, stage) => stage), ...(payload.comparisonBaseline ? { comparisonBaseline: payload.comparisonBaseline } : {}) };
    try { immutable(consumed, { planId: input.planId, planFingerprint: input.planFingerprint, runId: input.runId, consumedAt: binding.approval.approvedAt }); }
    catch (err) { if (err.code === 'EEXIST') throw conflict('Execution plan already consumed; request a new plan'); throw err; }
    const bindingFile = safe(plans, `bindings/${input.runId}.json`);
    immutable(bindingFile, binding);
    return start({ mode: 'run', runId: input.runId, startStage: 0, endStage: 13 }, bindingFile, binding);
  }
  function acknowledge(input) {
    if (!input || !validId(input.runId) || !Number.isInteger(input.stage) || typeof input.reviewer !== 'string' || !input.reviewer.trim() || input.reviewer.length > 80 || (input.note !== undefined && (typeof input.note !== 'string' || input.note.length > 1000))) throw new Error('Invalid review');
    if (Object.keys(input).some(key => !['runId', 'stage', 'reviewer', 'note', 'gateSha256'].includes(key))) throw new Error('Unsupported review field');
    const evidence = stageEvidence(input.runId, input.stage);
    if (evidence.result?.status !== 'WARNING' || evidence.gate?.status !== 'WARNING' || evidence.result.gateSha256 !== evidence.gateSha256 || input.gateSha256 !== evidence.gateSha256) throw new Error('Only an unchanged executed WARNING gate can be acknowledged');
    const record = { runId: input.runId, stage: input.stage, reviewer: input.reviewer.trim(), note: input.note || '', gateSha256: evidence.gateSha256, reviewedAt: new Date().toISOString(), decision: 'ACKNOWLEDGED_ONLY' };
    const reviewId = `${input.runId}-stage-${input.stage}-review`;
    if (fs.existsSync(safe(metadata, `${reviewId}.json`))) throw new Error('Review already recorded; existing audit record is immutable');
    save(reviewId, record);
    return record;
  }
  function evidenceFile(id, name) {
    if (typeof name !== 'string' || name.length > 300 || !/^(workspace\/(reports|artifacts|tests\/test_results)\/|publication\/)/.test(name) || !/\.(md|html|pdf|json|csv|xlsx|log|mldatx|tar\.gz|sha256)$/.test(name) || name.split('/').some(part => part === '..' || part === '.' || !part)) throw new Error('Invalid evidence path');
    // Downloads are limited to discovered stage evidence, never arbitrary workspace files.
    const allowed = contracts.stages.some(stage => stageEvidence(id, stage.id).files.some(file => file.path === name));
    if (!allowed) throw new Error('Evidence is not in the stage inventory');
    const file = safe(runPath(id), name);
    if (!fs.statSync(file).isFile()) throw new Error('Invalid evidence file');
    return file;
  }
  function tail(file) {
    if (!fs.existsSync(file)) return '';
    if (fs.lstatSync(file).isSymbolicLink() || !fs.lstatSync(file).isFile()) throw new Error('Invalid log');
    const fileFd = fs.openSync(file, 'r');
    try {
      const size = fs.fstatSync(fileFd).size;
      const buffer = Buffer.alloc(Math.min(size, 65536));
      fs.readSync(fileFd, buffer, 0, buffer.length, Math.max(0, size - buffer.length));
      return buffer.toString('utf8');
    } finally { fs.closeSync(fileFd); }
  }
  const server = http.createServer(async (req, res) => {
    const address = server.address();
    if (!address) { res.writeHead(503, { Connection: 'close' }); res.end(); return; }
    const origin = `http://127.0.0.1:${address.port}`;
    const send = (code, value) => { res.writeHead(code, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' }); res.end(JSON.stringify(value)); };
    if (req.headers.host !== origin.slice(7) || (req.headers.origin && req.headers.origin !== origin)) return send(403, { error: 'Local same-origin requests only' });
    try {
      const url = new URL(req.url, origin);
      if (req.method === 'GET' && url.pathname === '/api/session') return send(200, { token });
      if (req.method === 'GET' && url.pathname === '/api/plan') return send(200, contracts);
      if (req.method === 'GET' && url.pathname === '/api/runs') return send(200, list());
      const changeRoute = url.pathname.match(/^\/api\/runs\/([A-Za-z0-9_-]{1,80})\/change-plan$/);
      if (req.method === 'GET' && changeRoute) {
        const release = url.searchParams.get('release') || 'false';
        if (!['true', 'false'].includes(release)) throw new Error('Invalid release selector');
        return send(200, changePlan(changeRoute[1], release === 'true'));
      }
      const freshRoute = url.pathname.match(/^\/api\/runs\/([A-Za-z0-9_-]{1,80})\/fresh-impact$/);
      if (req.method === 'GET' && freshRoute) return send(200, freshImpact(freshRoute[1]));
      const outputsRoute = url.pathname.match(/^\/api\/runs\/([A-Za-z0-9_-]{1,80})\/outputs$/);
      if (req.method === 'GET' && outputsRoute) return send(200, { schemaVersion: '1.0.0', runId: outputsRoute[1], outputs: contracts.stages.map(stage => stageEvidence(outputsRoute[1], stage.id).output) });
      const evidenceRoute = url.pathname.match(/^\/api\/runs\/([A-Za-z0-9_-]{1,80})\/(stages\/(\d+)|evidence)$/);
      if (req.method === 'GET' && evidenceRoute) {
        if (evidenceRoute[3] !== undefined) return send(200, stageEvidence(evidenceRoute[1], Number(evidenceRoute[3])));
        const file = evidenceFile(evidenceRoute[1], url.searchParams.get('file'));
        res.writeHead(200, { 'Content-Type': 'application/octet-stream', 'Content-Disposition': `attachment; filename="${path.basename(file).replace(/[^A-Za-z0-9_.-]/g, '_')}"`, 'Content-Length': fs.statSync(file).size, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Content-Security-Policy': "sandbox; default-src 'none'" });
        const stream = fs.createReadStream(file);
        stream.on('error', () => res.destroy());
        res.on('close', () => stream.destroy());
        stream.pipe(res);
        return;
      }
      const match = url.pathname.match(/^\/api\/runs\/([A-Za-z0-9_-]{1,80})(\/log)?$/);
      if (req.method === 'GET' && match) {
        if (!match[2]) return send(200, detail(match[1]));
        const stage = url.searchParams.get('stage');
        const attempt = url.searchParams.get('attempt') || '0';
        let log;
        if (stage === null) log = safe(metadata, `${match[1]}.log`);
        else {
          if (!/^(?:[0-9]|1[0-3])$/.test(stage) || !/^[01]$/.test(attempt)) throw new Error('Invalid log selector');
          log = safe(runPath(match[1]), `stage-${stage}-attempt-${attempt}.log`);
        }
        return send(200, { text: tail(log) });
      }
      if (req.method === 'POST' && ['/api/jobs', '/api/reviews', '/api/execution-plans'].includes(url.pathname)) {
        if (req.headers.origin !== origin || req.headers['x-rasp-token'] !== token || req.headers['content-type'] !== 'application/json') return send(403, { error: 'Valid local session required' });
        let body = '';
        for await (const chunk of req) { body += chunk; if (Buffer.byteLength(body) > 4096) return send(413, { error: 'Request too large' }); }
        const input = JSON.parse(body);
        if (url.pathname === '/api/reviews') return send(201, acknowledge(input));
        if (url.pathname === '/api/execution-plans') return send(201, issuePlan(input));
        if (input && ['planId', 'planFingerprint', 'approval'].some(key => Object.hasOwn(input, key))) return send(202, startApproved(input));
        if (!input || typeof input !== 'object' || Array.isArray(input) || Object.keys(input).some(k => !['mode', 'runId', 'startStage', 'endStage'].includes(k))) throw new Error('Unsupported request field');
        return send(202, start(input));
      }
      const assets = { '/': ['index.html', 'text/html'], '/app.js': ['app.js', 'text/javascript'], '/style.css': ['style.css', 'text/css'] };
      if (req.method === 'GET' && assets[url.pathname]) {
        const [name, type] = assets[url.pathname];
        res.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Content-Security-Policy': "default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'" });
        return res.end(fs.readFileSync(path.join(here, 'public', name)));
      }
      send(404, { error: 'Not found' });
    } catch (err) { send(err.statusCode === 409 ? 409 : 400, { error: err.message }); }
  });
  return { server, close: async () => {
    if (active) throw new Error('Cannot close while a worker runs; wait for completion');
    await new Promise(resolve => server.close(resolve));
    fs.closeSync(fd); fs.unlinkSync(lock);
  }, isBusy: () => Boolean(active) };
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const port = Number(process.env.RASP_DASHBOARD_PORT || 8787);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('Invalid dashboard port');
  const app = createApp();
  app.server.listen(port, '127.0.0.1', () => console.log(`RASP dashboard: http://127.0.0.1:${port}`));
  for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, async () => {
    if (app.isBusy()) return console.error('Worker is active; wait for completion before stopping the dashboard.');
    await app.close(); process.exit(0);
  });
}
