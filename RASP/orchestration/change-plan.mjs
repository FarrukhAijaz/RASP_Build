import { createHash } from 'node:crypto';

const hash = bytes => bytes === null ? null : createHash('sha256').update(bytes).digest('hex');

/** Compare source snapshots and conservatively describe downstream impact, never execute it. */
export function requirementsChangePlan({ runId, sourcePath, baselineSourcePath, currentSource, baselineSource, release = false, requirements = [], modelSpec = {}, testMapping = {} }) {
  const currentHash = hash(currentSource), baselineHash = hash(baselineSource);
  const comparable = currentHash !== null && baselineHash !== null && sourcePath === baselineSourcePath;
  const changed = comparable ? currentHash !== baselineHash : null;
  const candidateIds = [...new Set(requirements.map(item => item.RequirementID).filter(id => typeof id === 'string'))].sort();
  const dependencies = candidateIds.map(requirementId => ({
    requirementId,
    modelElements: (Array.isArray(modelSpec.components) ? modelSpec.components : []).filter(component => Array.isArray(component.requirements) && component.requirements.includes(requirementId)).map(component => component.id).filter(id => typeof id === 'string'),
    testIds: [...new Set((Array.isArray(testMapping.mapping) ? testMapping.mapping : []).filter(item => item.requirementId === requirementId).flatMap(item => Array.isArray(item.testIds) ? item.testIds : []).filter(id => typeof id === 'string'))],
    advisorStage: 7, milStage: 10, generatedComponentStage: 11, silStage: 12
  }));
  const rerun = release || changed === true;
  return {
    schemaVersion: '1.0.0', baselineRunId: runId,
    detection: { sourcePath, baselineSourcePath, currentHash, baselineHash, changed, status: !comparable ? 'BASELINE_UNAVAILABLE' : changed ? 'CHANGED' : 'UNCHANGED' },
    idImpact: { resolved: false, changedIds: null, candidateIds, reason: 'Text-source IDs are assigned by Stage 1. Exact added/modified/deleted IDs require isolated ingestion and Stage 3 impact analysis.' },
    dependencies, dependencyEvidence: 'Selected run snapshot only; advisory, not a verified requirement-to-model-to-code trace graph.',
    release, scope: !comparable ? 'BLOCKED' : rerun ? 'FULL_REGRESSION' : 'NO_SOURCE_CHANGE',
    proposedStages: comparable && rerun ? Array.from({ length: 14 }, (_, stage) => stage) : [],
    approvalRequired: ['Explicit approval of a new isolated execution', 'Human review of requirement interpretation and functional model/specification changes'],
    warnings: [
      'Source-only comparison does not detect changes to tests, model specifications, configuration or toolchains.',
      'Model dependencies and tests cannot justify skipping stages until fresh ingestion, impact analysis and traceability verification.',
      'This plan neither updates requirements/model files nor launches jobs. Existing gate, release regression and MIL/SIL policies remain authoritative.'
    ],
    nextAction: !comparable ? 'Select a run containing the same configured requirements source snapshot.' : changed ? 'Review the source change, then explicitly launch a new isolated Stage 0–13 run; resolve IDs in Stages 1–3 and approve any functional changes.' : release ? 'Explicitly launch a new isolated Stage 0–13 release regression.' : 'No requirements-source rerun proposed. Other input changes still require review.'
  };
}
