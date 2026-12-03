#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
scratch="$repo/agents/runtime/.test-fixtures/bound-supervisor-$$"
mkdir -p "$scratch"
trap 'rm -rf -- "$scratch"' EXIT
fixture="$scratch/project"
mkdir -p "$fixture/agents/runtime" "$fixture/orchestration" "$fixture/requirements" "$fixture/pipeline"
cp "$repo/agents/runtime/supervise.sh" "$repo/agents/runtime/filter-plugin-warnings.mjs" "$repo/agents/runtime/plugin-warning-policy.json" "$fixture/agents/runtime/"
cp "$repo/orchestration/source-binding.mjs" "$repo/orchestration/fresh-impact.mjs" "$fixture/orchestration/"
jq '.stages |= map(.kind="matlab")' "$repo/agents/stage_contracts.json" > "$fixture/agents/stage_contracts.json"
printf 'new requirements source\n' > "$fixture/requirements/requirements.txt"
printf '{"requirementsSources":{"primary":"requirements/requirements.txt"}}\n' > "$fixture/pipeline/pipeline_config.json"
printf 'approved\n' > "$fixture/input.txt"
chmod +x "$fixture/input.txt"
git -C "$fixture" init -q
git -C "$fixture" fetch --quiet --no-tags "$repo" HEAD
git -C "$fixture" reset --quiet --mixed FETCH_HEAD
cat > "$scratch/fake-matlab" <<'RUNNER'
#!/usr/bin/env bash
set -euo pipefail
node --input-type=module - "$*" <<'JS'
import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
const hash = text => createHash('sha256').update(text).digest('hex');
const contracts = JSON.parse(fs.readFileSync('agents/stage_contracts.json'));
const contract = contracts.stages.find(item => process.argv[2].includes(item.entrypoint));
if (!contract) throw new Error('Unknown fake stage');
fs.appendFileSync(process.env.FAKE_STAGE_MARKER, `${contract.id}\n`);
const write = (file, value) => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, typeof value === 'string' ? value : JSON.stringify(value)); };
const sourceHash = hash(fs.readFileSync('requirements/requirements.txt'));
const requirements = [{ RequirementID: 'REQ-1', Title: 'Added', Description: 'text' }];
if (contract.id === 1) {
  write('requirements/requirements.json', requirements);
  write('requirements/requirements_manifest.json', { sourceHash, sourceRelPath: 'requirements/requirements.txt', sourceHashAlgorithm: 'SHA-256', parserVersion: '1.0.0', requirementCount: 1 });
}
if (contract.id === 3) {
  const baseline = JSON.parse(fs.readFileSync('requirements/requirements_baseline.json'));
  write('requirements/impact_analysis.json', { sourceHash, sourceHashChangedSincePreviousRun: baseline.sourceHash !== sourceHash, addedIds: ['REQ-1'], modifiedIds: [], unchangedIds: [], deletedIds: ['REQ-2'], impactedRequirementIds: ['REQ-1'] });
  write('requirements/requirements_baseline.json', { sourceHash, requirements: [{ id: 'REQ-1', contentHash: hash('Added|text') }] });
}
write(contract.gate, contract.gateKind === 'report' ? '## Overall Status: PASSED\n' : { status: 'PASSED', errors: [], metrics: { scope: 'ALL', untraced: 0, brokenLinks: 0, missingLinks: 0, orphanLinks: 0, failedChecks: 0, passed: 1, testsTotal: 1, failed: 0, requirementsVerified: 1, requirements: 1, errors: 0, signalsDifferent: 0, cyclesCompared: 1, checksumsVerified: true, published: true } });
JS
RUNNER
chmod +x "$scratch/fake-matlab"
export RASP_AGENT_RUNS_DIR="$scratch/runs" RASP_MATLAB_BIN="$scratch/fake-matlab" RASP_AGENT_RETRIES=0 FAKE_STAGE_MARKER="$scratch/stages"
export SOURCE_FIXTURE="$fixture" BINDING_DEST="$scratch/binding.json" BINDING_TOOL="$repo/orchestration/source-binding.mjs"
node --input-type=module <<'JS'
import fs from 'node:fs';
import { createHash } from 'node:crypto';
const { captureSourceManifest, fingerprintPlan } = await import(process.env.BINDING_TOOL);
const hash = text => createHash('sha256').update(text).digest('hex');
const comparisonBaseline = { sourceHash: hash('old source'), requirements: [{ id: 'REQ-2', contentHash: hash('Deleted|text') }] };
const payload = { planId: 'fixture-plan', baselineRunId: 'BASE', release: false, sourceSnapshot: captureSourceManifest(process.env.SOURCE_FIXTURE), comparisonBaseline, detection: { sourcePath: 'requirements/requirements.txt' }, proposedStages: Array.from({ length: 14 }, (_, i) => i) };
fs.writeFileSync(process.env.BINDING_DEST, JSON.stringify({ ...payload, schemaVersion: '1.0.0', planPayload: payload, planFingerprint: fingerprintPlan(payload), approval: { decision: 'EXECUTE_ISOLATED_ONLY', reviewer: 'fake test operator', note: 'No MATLAB launched', approvedAt: new Date().toISOString() } }));
JS
export RASP_AGENT_BINDING_FILE="$scratch/binding.json"
run() { bash "$fixture/agents/runtime/supervise.sh" "$@"; }
expect_fail() { if "$@" > "$scratch/failure" 2>&1; then echo 'Expected bound rejection' >&2; exit 1; fi; }
printf 'mutation before clone\n' > "$fixture/input.txt"
expect_fail run run STALE 0 13
jq -e '.status=="BLOCKED"' "$scratch/runs/STALE/status.json" >/dev/null
[[ ! -f "$scratch/stages" && ! -f "$scratch/runs/STALE/checkpoint-checksums.txt" ]]
printf 'approved\n' > "$fixture/input.txt"
run run BOUND 0 13
jq -e '.status=="COMPLETED"' "$scratch/runs/BOUND/status.json" >/dev/null
[[ $(wc -l < "$scratch/stages") == 14 ]]
jq -e '.executionBinding.comparisonBaselineAvailable==true and .executionBinding.freshImpactAvailable==false and .executionBinding.baselineProvisioning.verified==true' "$scratch/runs/BOUND/request.json" >/dev/null
jq -e '.requirements[0].id=="REQ-2"' "$scratch/runs/BOUND/impact-baseline.json" >/dev/null
jq -e '.requirements[0].id=="REQ-1"' "$scratch/runs/BOUND/workspace/requirements/requirements_baseline.json" >/dev/null
node --input-type=module - "$scratch/runs/BOUND" "$repo/orchestration/fresh-impact.mjs" "$repo/orchestration/stage-output.mjs" "$repo/orchestration/server.mjs" <<'JS'
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
const [dir, module, outputModule, serverModule] = process.argv.slice(2);
const { buildFreshImpact, impactArtifacts } = await import(module);
const { stageOutput } = await import(outputModule);
const read = name => fs.readFileSync(path.join(dir, name));
const json = name => JSON.parse(read(name));
const hash = name => createHash('sha256').update(read(name)).digest('hex');
const requestSchema = JSON.parse(fs.readFileSync(path.resolve(path.dirname(serverModule), '../agents/schemas/request.schema.json')));
const request = json('request.json');
for (const field of requestSchema.required) assert.ok(Object.hasOwn(request, field), `Missing request field ${field}`);
for (const field of Object.keys(request)) assert.ok(Object.hasOwn(requestSchema.properties, field), `Unexpected request field ${field}`);
const bindingSchema = requestSchema.properties.executionBinding;
for (const field of bindingSchema.required) assert.ok(Object.hasOwn(request.executionBinding, field), `Missing binding field ${field}`);
for (const field of Object.keys(request.executionBinding)) assert.ok(Object.hasOwn(bindingSchema.properties, field), `Unexpected binding field ${field}`);
const fullScope = requestSchema.allOf[0].then;
for (const field of ['startStage', 'endStage', 'retries']) assert.equal(request[field], fullScope.properties[field].const);
const sha256Pattern = new RegExp(requestSchema.$defs.sha256.pattern);
for (const field of ['planFingerprint', 'sourceManifestSha256', 'bindingSha256', 'impactBaselineSha256']) assert.match(request.executionBinding[field], sha256Pattern);
assert.equal(request.executionBinding.freshImpactAvailable, bindingSchema.properties.freshImpactAvailable.const);
const provisionSchema = bindingSchema.properties.baselineProvisioning.anyOf.find(item => item.type === 'object');
for (const field of provisionSchema.required) assert.ok(Object.hasOwn(request.executionBinding.baselineProvisioning, field));
assert.equal(request.executionBinding.baselineProvisioning.path, provisionSchema.properties.path.const);
assert.equal(request.executionBinding.baselineProvisioning.verified, provisionSchema.properties.verified.const);
const stages = json('stage_contracts.json').stages;
const stageEvidence = [0,1,2,3].map(stage => { const file = `workspace/${stages.find(item => item.id === stage).gate}`; const evidence = { runId: 'BOUND', stage, executed: true, result: json(`stage-${stage}-result.json`), gate: { report: read(file).toString() }, gateSha256: hash(file), files: [] }; return { ...evidence, output: stageOutput(evidence) }; });
const values = impactArtifacts.map(file => json(`workspace/${file}`));
const output = buildFreshImpact({ runId: 'BOUND', binding: json('execution-binding.json'), comparisonBaseline: json('impact-baseline.json'), provenance: json('fresh-impact-provenance.json'), manifest: values[0], requirements: values[1], impact: values[2], newBaseline: values[3], stageEvidence, artifactDigests: Object.fromEntries(impactArtifacts.map(file => [file, hash(`workspace/${file}`)])), bindingSha256: hash('execution-binding.json'), impactBaselineSha256: hash('impact-baseline.json') });
assert.equal(output.status, 'VERIFIED', JSON.stringify(output));
assert.deepEqual(output.changedIds, ['REQ-1','REQ-2']);
const { createApp } = await import(serverModule);
const app = createApp({ repo: process.env.SOURCE_FIXTURE, runs: path.dirname(dir) });
await new Promise(resolve => app.server.listen(0, '127.0.0.1', resolve));
try {
  const origin = `http://127.0.0.1:${app.server.address().port}`;
  const actual = await (await fetch(`${origin}/api/runs/BOUND/fresh-impact`)).json();
  assert.equal(actual.status, 'VERIFIED', JSON.stringify(actual));
  assert.deepEqual(actual.changedIds, ['REQ-1','REQ-2']);
  const receiptPath = path.join(dir, 'fresh-impact-provenance.json');
  const receiptBytes = fs.readFileSync(receiptPath);
  const receiptMode = fs.statSync(receiptPath).mode & 0o777;
  fs.chmodSync(receiptPath, 0o600);
  try {
    fs.appendFileSync(receiptPath, '\n');
    const tampered = await (await fetch(`${origin}/api/runs/BOUND/fresh-impact`)).json();
    assert.equal(tampered.status, 'BLOCKED');
    assert.match(tampered.errors.join(' '), /receipt checksum mismatch/);
  } finally { fs.writeFileSync(receiptPath, receiptBytes); fs.chmodSync(receiptPath, receiptMode); }
  const checksumPath = path.join(dir, 'fresh-impact.sha256');
  const checksumBytes = fs.readFileSync(checksumPath);
  try { fs.unlinkSync(checksumPath); assert.equal((await (await fetch(`${origin}/api/runs/BOUND/fresh-impact`)).json()).status, 'BLOCKED'); }
  finally { fs.writeFileSync(checksumPath, checksumBytes); }
  assert.equal((await (await fetch(`${origin}/api/runs/BOUND/fresh-impact`)).json()).status, 'VERIFIED');
  const gatePath = path.join(dir, 'workspace', stages.find(item => item.id === 3).gate);
  const original = fs.readFileSync(gatePath);
  try { fs.writeFileSync(gatePath, '## Overall Status: FAILED\n'); assert.equal((await (await fetch(`${origin}/api/runs/BOUND/fresh-impact`)).json()).status, 'BLOCKED'); }
  finally { fs.writeFileSync(gatePath, original); }
} finally { await app.close(); }
JS
printf 'live source changed after execution\n' > "$fixture/input.txt"
run resume BOUND
[[ $(wc -l < "$scratch/stages") == 14 ]]
chmod -x "$scratch/runs/BOUND/workspace/input.txt"
expect_fail run resume BOUND
chmod +x "$scratch/runs/BOUND/workspace/input.txt"
chmod u+w "$scratch/runs/BOUND/impact-baseline.json"
printf 'tampered\n' >> "$scratch/runs/BOUND/impact-baseline.json"
expect_fail run resume BOUND
printf 'Bound supervisor tests passed: stale snapshot executes zero stages, full fake regression, immutable baseline provisioning, fresh producer capture, deleted IDs, resume independent of live inputs, mode and baseline tamper rejection.\n'
