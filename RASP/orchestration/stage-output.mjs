const stageNames = [
  'PROJECT_INITIALIZATION', 'REQUIREMENTS_INGESTION', 'REQUIREMENTS_MANAGEMENT',
  'QUALITY_AND_CHANGE_ANALYSIS', 'MODEL_CREATION', 'TRACEABILITY',
  'AUTOSAR_CONFIGURATION', 'MODEL_ADVISOR_CHECKS', 'TEST_INPUT_VALIDATION',
  'TEST_SUITE_AND_HARNESS', 'MODEL_IN_THE_LOOP_TESTING', 'AUTOSAR_CODE_GENERATION',
  'SOFTWARE_IN_THE_LOOP_TESTING', 'FINAL_REPORTING_AND_ARTIFACT_PACKAGING'
];
const accepted = new Set(['PASSED', 'WARNING']);
const strings = value => Array.isArray(value) ? value.filter(item => typeof item === 'string') : [];

/** Adapt inspected evidence without modifying or replacing the native gate. */
export function stageOutput(evidence) {
  const { runId, stage: stageId, result, gate, gateSha256 = null, files = [] } = evidence;
  if (!Number.isInteger(stageId) || !stageNames[stageId]) throw new Error('Invalid stage output selector');
  const reportStatus = typeof gate?.report === 'string'
    ? gate.report.match(/^## Overall Status: (PASSED|WARNING|FAILED)\s*$/m)?.[1] : null;
  const gateStatus = reportStatus || gate?.status || null;
  const matched = Boolean(result?.gateSha256 && gateSha256 && result.gateSha256 === gateSha256);
  let status = 'NOT_EXECUTED';
  const diagnostics = [];
  if (result?.status === 'FAILED') status = 'FAILED';
  else if (result) {
    if (accepted.has(result.status) && matched && result.status === gateStatus && strings(gate?.errors).length === 0) status = result.status;
    else { status = 'INVALID_EVIDENCE'; diagnostics.push('Executed result does not match an unchanged accepted native gate.'); }
  }
  const verified = accepted.has(status);
  const metrics = verified && gate?.metrics && typeof gate.metrics === 'object' && !Array.isArray(gate.metrics) ? gate.metrics : {};
  return {
    schemaVersion: '1.0.0', runId, stage: stageNames[stageId], stageId, status,
    errors: verified ? strings(gate?.errors) : result?.status === 'FAILED' ? [result.reason || 'Supervisor execution failed'] : [],
    warnings: verified ? strings(gate?.warnings) : [],
    information: verified ? strings(gate?.information) : [],
    limitations: verified ? strings(gate?.limitations) : [],
    artifacts: files.map(file => file.path), metrics,
    nextStage: stageNames[stageId + 1] || null,
    execution: { executed: Boolean(result), attempt: result?.attempt ?? null, rollback: result?.rollback ?? null, startedAt: result?.startedAt ?? null, finishedAt: result?.finishedAt ?? null },
    evidence: { gateStatus, gateSha256, resultGateSha256: result?.gateSha256 ?? null, integrity: !result ? 'UNEXECUTED' : result.status === 'FAILED' ? 'FAILED_EXECUTION' : verified ? 'VERIFIED' : 'INVALID', diagnostics }
  };
}
