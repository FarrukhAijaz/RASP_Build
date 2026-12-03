import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const sha = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const atomic = (file, value) => {
  const temporary = `${file}.${crypto.randomUUID()}.pending`;
  fs.writeFileSync(temporary, `${JSON.stringify(value)}\n`, { flag: 'wx', mode: 0o600 });
  fs.renameSync(temporary, file);
};
const assert = (condition, message) => { if (!condition) throw new Error(message); };
const existing = file => fs.existsSync(file);
const canonical = file => fs.realpathSync(file);
const same = (a, b, keys) => keys.every(key => a[key] === b[key]);
const identity = ['requestId', 'requestSha256', 'runId', 'stage', 'attempt', 'sessionId', 'entrypointSha256'];
const allowed = [
  'stage0_project_initialization/validate_stage0', 'stage1_requirements_ingestion/ingest_requirements',
  'stage2_requirements_management/create_update_requirements_set', 'stage3_quality_and_change_analysis/analyze_requirements',
  'stage4_model_creation/generate_model', 'stage5_traceability_validation/check_traceability',
  'stage6_autosar_configuration/configure_autosar', 'stage7_model_advisor_checks/run_model_advisor_checks',
  'stage8_test_input_validation/run_test_input_validation', 'stage9_test_suite_and_harness/run_test_suite_creation',
  'stage10_model_in_the_loop_testing/run_mil_testing', 'stage11_autosar_c_code_generation/run_code_generation',
  'stage12_software_in_the_loop_testing/run_sil_testing'
].map(value => `pipeline/${value}.m`);

function sealed(runDir) {
  for (const line of fs.readFileSync(path.join(runDir, 'contracts.sha256'), 'utf8').trim().split('\n')) {
    const match = /^([a-f0-9]{64})  (.+)$/.exec(line);
    assert(match && sha(match[2]) === match[1], 'Sealed run inputs changed');
  }
}
function validated(requestFile) {
  assert(path.isAbsolute(requestFile) && canonical(requestFile) === requestFile, 'Request must be a canonical absolute file');
  const request = read(requestFile);
  const directory = path.dirname(requestFile);
  const runDir = canonical(request.runDirectory);
  assert(directory.startsWith(`${runDir}/mcp-stage-${request.stage}-attempt-${request.attempt}/`) &&
    path.basename(directory) === request.requestId && path.basename(requestFile) === 'request.json', 'Invalid request location');
  assert(request.schemaVersion === '1.0.0' && request.backend === 'mcp' && request.dedicatedSessionRequired === true, 'Invalid transport contract');
  assert(/^[A-Za-z0-9_-]{1,80}$/.test(request.runId) && /^[A-Za-z0-9_-]{1,80}$/.test(request.sessionId) &&
    /^[a-f0-9-]{36}$/.test(request.requestId), 'Invalid request identity');
  assert(Number.isInteger(request.stage) && request.stage >= 0 && request.stage <= 12 &&
    Number.isInteger(request.attempt) && request.attempt >= 0 && request.attempt <= 1, 'Invalid stage or attempt');
  assert(Number.isSafeInteger(request.supervisorPid) && request.supervisorPid > 0 &&
    Number.isSafeInteger(request.deadline) && request.deadline > request.createdAt, 'Invalid request lifetime');
  assert(sha(requestFile) === fs.readFileSync(`${requestFile}.sha256`, 'utf8').trim(), 'Request seal changed');
  assert(request.workspace === canonical(path.join(runDir, 'workspace')) && path.basename(runDir) === request.runId, 'Workspace mismatch');
  sealed(runDir);
  const run = read(path.join(runDir, 'request.json'));
  assert(run.backend === 'mcp' && run.sessionId === request.sessionId && run.runId === request.runId &&
    request.stage >= run.startStage && request.stage <= run.endStage && request.attempt <= run.retries, 'Run binding mismatch');
  const contractFile = path.join(runDir, 'stage_contracts.json');
  const contract = read(contractFile).stages.find(stage => stage.id === request.stage);
  assert(contract && contract.kind === 'matlab' && contract.entrypoint === allowed[request.stage] &&
    contract.entrypoint === request.entrypoint && contract.gate === request.gate, 'Entrypoint is not allowlisted');
  const entry = path.join(request.workspace, request.entrypoint);
  assert(canonical(entry) === entry && sha(entry) === request.entrypointSha256 &&
    sha(contractFile) === request.contractsSha256 &&
    sha(path.join(request.workspace, 'agents/runtime/rasp_execute_stage.m')) === request.dispatcherSha256 &&
    sha(path.join(request.workspace, 'agents/runtime/mcp-transport.mjs')) === request.transportSha256, 'Entrypoint, dispatcher or contracts changed');
  return { request, directory, runDir, expected: { ...request, requestSha256: sha(requestFile) } };
}
function current(context) {
  const active = read(path.join(context.runDir, 'active-mcp.json'));
  assert(active.requestFile === path.join(context.directory, 'request.json') &&
    active.requestSha256 === context.expected.requestSha256, 'Request is not the active dispatch');
}
function receipt(requestFile) {
  const context = validated(requestFile);
  const claim = read(path.join(context.directory, 'claim.json'));
  const done = read(path.join(context.directory, 'receipt.json'));
  assert(same(claim, context.expected, identity) && same(done, context.expected, identity) &&
    done.claimSha256 === sha(path.join(context.directory, 'claim.json')) && done.matlabPid === claim.matlabPid &&
    done.status === 'COMPLETED' && Number.isInteger(done.exitCode) && done.exitCode >= 0 && done.exitCode <= 255 &&
    Number.isSafeInteger(done.completedAt) && done.completedAt >= claim.startedAt, 'Invalid or replayed completion receipt');
  const gateFile = path.join(context.request.workspace, context.request.gate);
  const gateHash = existing(gateFile) ? sha(gateFile) : null;
  assert(done.gateSha256 === gateHash, 'Gate changed after completion receipt');
  return { ...context, done };
}
export function claim(requestFile, sessionId, matlabPid) {
  const context = validated(requestFile);
  current(context);
  assert(sessionId === context.request.sessionId && Number.isSafeInteger(matlabPid) && matlabPid > 0, 'Dedicated session identity mismatch');
  assert(Date.now() <= context.request.deadline && !existing(path.join(context.directory, 'cancel.json')), 'Dispatch expired or cancelled');
  process.kill(context.request.supervisorPid, 0);
  const lock = spawnSync('flock', ['-n', path.join(context.runDir, 'lock'), 'true']);
  assert(lock.status === 1, 'Supervisor-held run lock is absent');
  const value = { ...Object.fromEntries(identity.map(key => [key, context.expected[key]])), matlabPid, startedAt: Date.now() };
  fs.writeFileSync(path.join(context.directory, 'claim.json'), `${JSON.stringify(value)}\n`, { flag: 'wx', mode: 0o600 });
  assert(Date.now() <= context.request.deadline && !existing(path.join(context.directory, 'cancel.json')), 'Dispatch cancelled during admission');
  return context.request;
}
export function complete(requestFile, sessionId, matlabPid, exitCode) {
  const context = validated(requestFile);
  current(context);
  const claimValue = read(path.join(context.directory, 'claim.json'));
  assert(same(claimValue, context.expected, identity) && claimValue.sessionId === sessionId && claimValue.matlabPid === matlabPid &&
    Number.isInteger(exitCode) && exitCode >= 0 && exitCode <= 255, 'Completion identity mismatch');
  assert(!existing(path.join(context.directory, 'receipt.json')), 'Receipt already exists');
  const gate = path.join(context.request.workspace, context.request.gate);
  const value = { ...claimValue, status: 'COMPLETED', completedAt: Date.now(), exitCode,
    claimSha256: sha(path.join(context.directory, 'claim.json')), gateSha256: existing(gate) ? sha(gate) : null };
  // Hard-link publication is atomic and cannot replace an existing completion receipt.
  const pending = path.join(context.directory, `receipt.${crypto.randomUUID()}.pending`);
  fs.writeFileSync(pending, `${JSON.stringify(value)}\n`, { flag: 'wx', mode: 0o600 });
  try { fs.linkSync(pending, path.join(context.directory, 'receipt.json')); } finally { fs.unlinkSync(pending); }
  return value;
}
async function serve(runDir, stage, attempt, sessionId, supervisorPid) {
  sealed(runDir);
  const contract = read(path.join(runDir, 'stage_contracts.json'));
  const selected = contract.stages.find(value => value.id === stage);
  assert(selected?.entrypoint === allowed[stage] && selected.kind === 'matlab', 'Invalid MATLAB stage');
  const seconds = contract.executionPolicy.timeoutSeconds;
  assert(Number.isInteger(seconds) && seconds > 0 && seconds <= 86400, 'Invalid timeout policy');
  const requestId = crypto.randomUUID();
  const directory = path.join(runDir, `mcp-stage-${stage}-attempt-${attempt}`, requestId);
  fs.mkdirSync(directory, { recursive: true, mode: 0o700 });
  const workspace = canonical(path.join(runDir, 'workspace'));
  const createdAt = Date.now();
  const requestFile = path.join(directory, 'request.json');
  const request = { schemaVersion: '1.0.0', backend: 'mcp', dedicatedSessionRequired: true, requestId,
    runId: path.basename(runDir), runDirectory: runDir, workspace, stage, attempt, sessionId, supervisorPid,
    entrypoint: selected.entrypoint, gate: selected.gate, createdAt, deadline: createdAt + seconds * 1000,
    entrypointSha256: sha(path.join(workspace, selected.entrypoint)), contractsSha256: sha(path.join(runDir, 'stage_contracts.json')),
    dispatcherSha256: sha(path.join(workspace, 'agents/runtime/rasp_execute_stage.m')),
    transportSha256: sha(path.join(workspace, 'agents/runtime/mcp-transport.mjs')) };
  atomic(requestFile, request);
  fs.writeFileSync(`${requestFile}.sha256`, `${sha(requestFile)}\n`, { flag: 'wx', mode: 0o600 });
  atomic(path.join(runDir, 'active-mcp.json'), { requestFile, requestSha256: sha(requestFile) });
  console.log(`RASP_MCP_REQUEST=${requestFile}`);
  const cancel = reason => {
    atomic(path.join(directory, 'cancel.json'), { reason, cancelledAt: Date.now(), requestId });
    console.error(`MCP execution UNCERTAIN: ${reason}; completion receipt required before recovery.`);
  };
  let interrupted = false;
  const signal = () => { interrupted = true; };
  process.on('SIGTERM', signal); process.on('SIGINT', signal);
  try {
    for (;;) {
      if (existing(path.join(directory, 'receipt.json'))) {
        try {
          const result = receipt(requestFile);
          current(result);
          return result.done.exitCode;
        } catch (error) { cancel(error.message); return 125; }
      }
      if (existing(path.join(directory, 'cancel.json'))) { console.error('MCP dispatch cancelled; quiescent completion receipt required.'); return 125; }
      if (interrupted || Date.now() > request.deadline) { cancel(interrupted ? 'Interrupted' : 'Timeout'); return 125; }
      await new Promise(resolve => setTimeout(resolve, 100));
    }
  } finally { process.off('SIGTERM', signal); process.off('SIGINT', signal); }
}
export function cancelDispatch(runDir) {
  const active = read(path.join(runDir, 'active-mcp.json'));
  const context = validated(active.requestFile);
  current(context);
  atomic(path.join(context.directory, 'cancel.json'), {
    reason: 'Operator cancelled transport; this does not stop MATLAB', cancelledAt: Date.now(), requestId: context.request.requestId
  });
}
export function recover(runDir) {
  const active = read(path.join(runDir, 'active-mcp.json'));
  const result = receipt(active.requestFile);
  current(result);
  return result.done;
}

if (process.argv[1] && canonical(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [operation, file, ...args] = process.argv.slice(2);
  try {
    if (operation === 'serve') process.exitCode = await serve(canonical(file), Number(args[0]), Number(args[1]), args[2], Number(args[3]));
    else if (operation === 'claim') console.log(JSON.stringify(claim(file, args[0], Number(args[1]))));
    else if (operation === 'complete') console.log(JSON.stringify(complete(file, args[0], Number(args[1]), Number(args[2]))));
    else if (operation === 'recover') console.log(JSON.stringify(recover(canonical(file))));
    else if (operation === 'cancel') cancelDispatch(canonical(file));
    else throw new Error('Usage: mcp-transport.mjs serve|claim|complete|recover|cancel ...');
  } catch (error) { console.error(error.message); process.exitCode = operation === 'serve' ? 125 : 1; }
}
