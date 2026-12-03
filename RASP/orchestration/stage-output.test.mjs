import { test } from 'node:test';
import assert from 'node:assert/strict';
import { stageOutput } from './stage-output.mjs';

const hash = 'a'.repeat(64);
const fixture = (stage = 12) => ({ runId: 'ADAPTER-TEST', stage, gateSha256: hash, result: { status: 'WARNING', gateSha256: hash, attempt: 0, rollback: false }, gate: { status: 'WARNING', warnings: ['Host qualification only'], errors: [], metrics: { passed: 27, failed: 0 } }, files: [{ path: 'workspace/reports/stage12_sil_report.md' }] });

test('common output preserves verified native decisions and metrics', () => {
  const evidence = fixture(), before = JSON.stringify(evidence);
  const output = stageOutput(evidence);
  assert.equal(output.stage, 'SOFTWARE_IN_THE_LOOP_TESTING');
  assert.equal(output.status, 'WARNING');
  assert.equal(output.metrics.passed, 27);
  assert.deepEqual(output.warnings, evidence.gate.warnings);
  assert.equal(output.evidence.integrity, 'VERIFIED');
  assert.equal(output.execution.startedAt, null);
  assert.equal(output.nextStage, 'FINAL_REPORTING_AND_ARTIFACT_PACKAGING');
  assert.equal(stageOutput(fixture(13)).nextStage, null);
  assert.equal(JSON.stringify(evidence), before);
});

test('report gates adapt without fabricated warnings or metrics', () => {
  for (let stage = 0; stage < 4; stage++) {
    const evidence = fixture(stage);
    evidence.result.status = 'PASSED';
    evidence.gate = { report: '# Exit criteria\n\n## Overall Status: PASSED\n' };
    const output = stageOutput(evidence);
    assert.equal(output.status, 'PASSED');
    assert.deepEqual(output.metrics, {});
    assert.deepEqual(output.warnings, []);
    evidence.gate.report = 'Text mentions Overall Status: PASSED but no gate heading';
    assert.equal(stageOutput(evidence).status, 'INVALID_EVIDENCE');
  }
});

test('missing, inherited, stale and contradictory evidence never becomes accepted', () => {
  const evidence = fixture();
  for (const change of [
    { gateSha256: null }, { gateSha256: 'b'.repeat(64) }, { gate: null },
    { gate: { status: 'PASSED' } }, { gate: { status: 'WARNING', errors: ['Native error'] } },
    { result: { status: 'PENDING' } }
  ]) {
    const output = stageOutput({ ...evidence, ...change });
    assert.equal(output.status, 'INVALID_EVIDENCE');
    assert.deepEqual(output.metrics, {});
  }
  const inherited = stageOutput({ ...evidence, result: null });
  assert.equal(inherited.status, 'NOT_EXECUTED');
  assert.equal(inherited.evidence.gateStatus, 'WARNING');
  assert.equal(inherited.execution.executed, false);
  assert.deepEqual(inherited.metrics, {});
  assert.equal(stageOutput({ runId: 'EMPTY', stage: 0 }).status, 'NOT_EXECUTED');
  assert.throws(() => stageOutput(fixture(14)), /Invalid stage/);
});

test('verified operating information and limitations do not reclassify warnings', () => {
  const evidence = fixture();
  evidence.gate.information = ['Explicit host profile', null, 7];
  evidence.gate.limitations = ['No ECU qualification'];
  const output = stageOutput(evidence);
  assert.deepEqual(output.information, ['Explicit host profile']);
  assert.deepEqual(output.limitations, ['No ECU qualification']);
  assert.deepEqual(output.warnings, ['Host qualification only']);
  assert.equal(output.status, 'WARNING');
  evidence.gate.status = evidence.result.status = 'PASSED';
  evidence.gate.warnings = [];
  assert.equal(stageOutput(evidence).status, 'PASSED');
});

test('historical evidence defaults additive fields to empty arrays', () => {
  const output = stageOutput(fixture());
  assert.deepEqual(output.information, []);
  assert.deepEqual(output.limitations, []);
});

test('unverified metadata is never exposed as trusted evidence', () => {
  const evidence = fixture();
  evidence.gate.information = ['Unverified operating policy'];
  evidence.gate.limitations = ['Unverified boundary'];
  for (const change of [{ result: null }, { gateSha256: 'b'.repeat(64) }, { result: { status: 'FAILED' } }]) {
    const output = stageOutput({ ...evidence, ...change });
    assert.deepEqual(output.information, []);
    assert.deepEqual(output.limitations, []);
    assert.deepEqual(output.warnings, []);
  }
});

test('failed execution remains failed even with an accepted restored gate', () => {
  const evidence = fixture();
  evidence.result = { status: 'FAILED', reason: 'Worker exit 1', rollback: true, attempt: 1 };
  const output = stageOutput(evidence);
  assert.equal(output.status, 'FAILED');
  assert.deepEqual(output.errors, ['Worker exit 1']);
  assert.deepEqual(output.metrics, {});
  assert.equal(output.execution.rollback, true);
  assert.equal(output.evidence.integrity, 'FAILED_EXECUTION');
});
