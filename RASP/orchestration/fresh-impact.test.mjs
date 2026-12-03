import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { buildFreshImpact, impactArtifacts } from './fresh-impact.mjs';
import { fingerprintPlan } from './source-binding.mjs';
const hash = text => createHash('sha256').update(text).digest('hex');
function fixture() {
  const runId = 'BOUND', sourceHash = hash('new source'), oldHash = hash('old source');
  const requirements = [{ RequirementID: 'REQ-1', Title: 'Changed', Description: 'text' }, { RequirementID: 'REQ-3', Title: 'Added', Description: 'text' }];
  const comparisonBaseline = { sourceHash: oldHash, requirements: [{ id: 'REQ-1', contentHash: hash('Previous|text') }, { id: 'REQ-2', contentHash: hash('Deleted|text') }] };
  const planPayload = { planId: 'plan', baselineRunId: 'BASE', release: false, proposedStages: Array.from({ length: 14 }, (_, i) => i), sourceSnapshot: { entries: [{ path: 'requirements/requirements.txt', status: 'file', sha256: sourceHash }] }, comparisonBaseline, detection: { sourcePath: 'requirements/requirements.txt' } };
  const binding = { ...planPayload, planPayload, planFingerprint: fingerprintPlan(planPayload) };
  const manifest = { sourceHash, sourceRelPath: 'requirements/requirements.txt', sourceHashAlgorithm: 'SHA-256', parserVersion: '1.0.0', requirementCount: 2 };
  const impact = { sourceHash, sourceHashChangedSincePreviousRun: true, addedIds: ['REQ-3'], modifiedIds: ['REQ-1'], unchangedIds: [], deletedIds: ['REQ-2'], impactedRequirementIds: ['REQ-1', 'REQ-3'] };
  const newBaseline = { sourceHash, requirements: requirements.map(item => ({ id: item.RequirementID, contentHash: hash(`${item.Title}|${item.Description}`) })) };
  const stageEvidence = [0, 1, 2, 3].map(stage => ({ runId, stage, gateSha256: hash(`gate${stage}`), result: { stage, status: 'PASSED', attempt: 0 }, output: { evidence: { integrity: 'VERIFIED' } } }));
  const artifactDigests = Object.fromEntries(impactArtifacts.map(file => [file, hash(file)]));
  const bindingSha256 = hash('binding'), impactBaselineSha256 = hash('baseline');
  const provenance = { runId, planFingerprint: binding.planFingerprint, bindingSha256, impactBaselineSha256, freshArtifacts: impactArtifacts.slice(0, 3), artifactDigests: { ...artifactDigests }, stages: stageEvidence.map(item => ({ stage: item.stage, result: { ...item.result }, gateSha256: item.gateSha256 })) };
  return { runId, binding, comparisonBaseline, manifest, requirements, impact, newBaseline, stageEvidence, artifactDigests, provenance, bindingSha256, impactBaselineSha256 };
}
test('fresh impact recomputes native hashes and includes deleted IDs in normalized impact', () => {
  const output = buildFreshImpact(fixture());
  assert.equal(output.status, 'VERIFIED', JSON.stringify(output));
  assert.deepEqual(output.changedIds, ['REQ-1', 'REQ-2', 'REQ-3']);
  assert.equal(output.fullRegressionRequired, true);
  assert.equal(output.approvalBoundary, 'ANALYSIS_ONLY');
});
test('inherited, stale, failed, contradictory and unowned fresh impact is blocked', () => {
  const mutations = [
    input => { delete input.provenance; },
    input => { input.provenance.runId = 'OTHER'; },
    input => { input.provenance.freshArtifacts = []; },
    input => { input.stageEvidence[3].output.evidence.integrity = 'INVALID'; },
    input => { input.stageEvidence[3].result.status = 'FAILED'; },
    input => { input.artifactDigests[impactArtifacts[0]] = hash('stale'); },
    input => { input.manifest.sourceHash = hash('unapproved'); },
    input => { input.impact.deletedIds = []; },
    input => { input.requirements.push(input.requirements[0]); },
    input => { input.newBaseline.requirements[0].contentHash = hash('wrong'); },
    input => { input.binding.comparisonBaseline = { sourceHash: hash('wrong'), requirements: [] }; }
  ];
  for (const mutate of mutations) { const input = fixture(); mutate(input); const output = buildFreshImpact(input); assert.equal(output.status, 'BLOCKED', JSON.stringify(output)); assert.equal(output.resolved, false); assert.equal(output.fullRegressionRequired, true); }
});
