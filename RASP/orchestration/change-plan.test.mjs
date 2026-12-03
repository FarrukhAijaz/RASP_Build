import { test } from 'node:test';
import assert from 'node:assert/strict';
import { requirementsChangePlan } from './change-plan.mjs';

const fixture = () => ({ runId: 'BASELINE', sourcePath: 'requirements/requirements.txt', baselineSourcePath: 'requirements/requirements.txt', currentSource: Buffer.from('source'), baselineSource: Buffer.from('source'), requirements: [{ RequirementID: 'REQ-DTC-002' }], modelSpec: { components: [{ id: 'Debounce', requirements: ['REQ-DTC-002'] }] }, testMapping: { mapping: [{ requirementId: 'REQ-DTC-002', testIds: ['TC-REQ-DTC-002-01'] }] } });

test('unchanged source proposes no source-driven execution', () => {
  const input = fixture(), before = JSON.stringify(input);
  const plan = requirementsChangePlan(input);
  assert.equal(plan.detection.status, 'UNCHANGED');
  assert.equal(plan.detection.currentHash, plan.detection.baselineHash);
  assert.deepEqual(plan.proposedStages, []);
  assert.deepEqual(plan.dependencies[0].modelElements, ['Debounce']);
  assert.deepEqual(plan.dependencies[0].testIds, ['TC-REQ-DTC-002-01']);
  assert.equal(JSON.stringify(input), before);
});

test('changed text proposes full scope without guessing changed IDs', () => {
  const plan = requirementsChangePlan({ ...fixture(), currentSource: Buffer.from('changed source') });
  assert.equal(plan.detection.status, 'CHANGED');
  assert.equal(plan.idImpact.resolved, false);
  assert.equal(plan.idImpact.changedIds, null);
  assert.deepEqual(plan.idImpact.candidateIds, ['REQ-DTC-002']);
  assert.deepEqual(plan.proposedStages, Array.from({ length: 14 }, (_, i) => i));
  assert.equal(plan.scope, 'FULL_REGRESSION');
  assert(plan.approvalRequired.length > 0);
});

test('release requires all stages even when source is unchanged', () => {
  const plan = requirementsChangePlan({ ...fixture(), release: true });
  assert.equal(plan.detection.changed, false);
  assert.equal(plan.scope, 'FULL_REGRESSION');
  assert.equal(plan.proposedStages.length, 14);
});

test('missing or relocated baseline blocks planning rather than assuming unchanged', () => {
  for (const change of [{ baselineSource: null }, { currentSource: null }, { baselineSourcePath: 'requirements/other.txt' }]) {
    const plan = requirementsChangePlan({ ...fixture(), ...change, release: true });
    assert.equal(plan.detection.status, 'BASELINE_UNAVAILABLE');
    assert.equal(plan.detection.changed, null);
    assert.equal(plan.scope, 'BLOCKED');
    assert.deepEqual(plan.proposedStages, []);
  }
});

test('missing dependency evidence never implies safe selective execution', () => {
  const plan = requirementsChangePlan({ ...fixture(), modelSpec: {}, testMapping: {}, currentSource: Buffer.from('changed') });
  assert.deepEqual(plan.dependencies[0].testIds, []);
  assert.deepEqual(plan.dependencies[0].modelElements, []);
  assert.equal(plan.proposedStages.length, 14);
});
