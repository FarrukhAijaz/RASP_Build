const $ = id => document.getElementById(id);
let token, contracts, plan, selectedStage = 12, selectedEvidence, evidenceVersion = 0;
let changeVersion = 0, logVersion = 0, detailVersion = 0, frozenPreview = null, approvalVersion = 0;
let approvalBusy = false, launchBusy = false, refreshPending = null, freshVersion = 0;
async function freshImpact() {
  const runId = $('runs').value, version = ++freshVersion;
  if (!runId) return;
  const data = await api(`/api/runs/${runId}/fresh-impact`);
  if (version !== freshVersion || runId !== $('runs').value) return;
  $('fresh-impact-state').textContent = data.status;
  $('fresh-impact-detail').textContent = JSON.stringify(data, null, 2);
}
function invalidateApproval(reason = 'Preview required') {
  ++approvalVersion;
  frozenPreview = null;
  $('approve-execution').disabled = true;
  $('approval-state').textContent = reason;
}
function updateApprovalControls() {
  $('approve-execution').disabled = approvalBusy || !frozenPreview || !$('change-run-id').checkValidity() || !$('execution-reviewer').value.trim();
}
const stageNames = ['Project setup', 'Requirements ingestion', 'Requirements management', 'Quality & change analysis', 'Model generation', 'Traceability', 'AUTOSAR configuration', 'Model Advisor', 'Test input validation', 'Test suite & harness', 'Model-in-the-loop', 'Code generation', 'Software-in-the-loop', 'Delivery packaging'];
async function api(url, body) {
  const response = await fetch(url, body ? { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Rasp-Token': token }, body: JSON.stringify(body) } : {});
  const result = await response.json();
  if (!response.ok) throw Object.assign(new Error(result.error || response.statusText), { status: response.status });
  return result;
}
function message(error) { $('message').textContent = error.message || error; }
async function log() {
  if (!$('runs').value) return;
  const runId = $('runs').value, selected = $('log-stage').value, version = ++logVersion;
  const suffix = selected ? `?stage=${selected}` : '';
  const result = await api(`/api/runs/${runId}/log${suffix}`);
  if (version === logVersion && runId === $('runs').value && selected === $('log-stage').value) $('log').textContent = result.text || '(No log yet)';
}
async function changePlan() {
  const runId = $('runs').value, policy = $('change-policy').value, version = ++changeVersion;
  if (!runId) return;
  let data;
  try { data = await api(`/api/runs/${runId}/change-plan?release=${policy}`); }
  catch (error) {
    if (version === changeVersion && runId === $('runs').value && policy === $('change-policy').value) {
      $('freeze-plan').disabled = true;
      $('change-state').textContent = 'UNAVAILABLE';
      $('change-summary').textContent = error.message;
      $('change-detail').textContent = 'No valid change plan is available for this baseline.';
    }
    return;
  }
  if (version !== changeVersion || runId !== $('runs').value || policy !== $('change-policy').value) return;
  $('freeze-plan').disabled = approvalBusy || data.proposedStages.length !== 14 || data.scope === 'BLOCKED';
  $('change-state').textContent = data.detection.status.replaceAll('_', ' ');
  $('change-summary').textContent = `${data.detection.sourcePath} · Scope: ${data.scope} · ${data.proposedStages.length} stages · ${data.nextAction}`;
  $('change-detail').textContent = JSON.stringify(data, null, 2);
}
$('check-change').onclick = () => changePlan().catch(message);
$('change-policy').onchange = () => { invalidateApproval('Planning policy changed — freeze a new preview'); changePlan().catch(message); };
$('execution-approval-form').addEventListener('input', updateApprovalControls);
$('change-run-id').addEventListener('input', () => invalidateApproval('Run identifier changed — freeze a new preview'));
$('freeze-plan').onclick = async () => {
  if (approvalBusy || $('freeze-plan').disabled) return;
  invalidateApproval('Freezing approved input scope…');
  const version = approvalVersion, baselineRunId = $('runs').value, release = $('change-policy').value === 'true';
  approvalBusy = true;
  $('freeze-plan').disabled = true;
  try {
    const preview = await api('/api/execution-plans', { baselineRunId, release });
    if (version !== approvalVersion || baselineRunId !== $('runs').value || release !== ($('change-policy').value === 'true')) return;
    frozenPreview = Object.freeze({ ...preview, runId: $('change-run-id').value });
    $('approval-preview').textContent = JSON.stringify(preview, null, 2);
    $('approval-state').textContent = 'Frozen snapshot ready · execution only · full regression';
  } catch (error) { if (version === approvalVersion) invalidateApproval(error.message); }
  finally { approvalBusy = false; updateApprovalControls(); await changePlan(); }
};
$('execution-approval-form').addEventListener('submit', async event => {
  event.preventDefault();
  if (approvalBusy || !frozenPreview || $('approve-execution').disabled) return;
  const preview = frozenPreview;
  const submission = { mode: 'run', runId: preview.runId, planId: preview.planId, planFingerprint: preview.planFingerprint, approval: { decision: 'EXECUTE_ISOLATED_ONLY', reviewer: $('execution-reviewer').value.trim(), note: $('execution-note').value } };
  if (!confirm(`Authorize Stages 0–13 for ${submission.runId} using frozen plan ${preview.planFingerprint}? This does not approve functional changes, repairs, warnings or promotion.`)) return;
  approvalBusy = true;
  invalidateApproval('Submitting execution-only approval…');
  $('freeze-plan').disabled = true;
  try {
    await api('/api/jobs', submission);
    $('approval-state').textContent = `Submitted ${submission.runId} · plan consumed`;
    message('Execution-only approval recorded; isolated full regression submitted.');
    await refresh();
    $('runs').value = submission.runId;
    await detail();
  } catch (error) {
    $('approval-state').textContent = error.status ? `Rejected: ${error.message} · freeze a new preview` : 'Submission outcome unknown — inspect the run before any new approval';
    message(error);
  } finally { approvalBusy = false; updateApprovalControls(); await changePlan(); }
});
async function evidence() {
  const runId = $('runs').value, version = ++evidenceVersion;
  $('acknowledge').disabled = true;
  if (!runId) return;
  const data = await api(`/api/runs/${runId}/stages/${selectedStage}`);
  if (version !== evidenceVersion || runId !== $('runs').value) return;
  selectedEvidence = data;
  $('evidence-title').textContent = `Stage ${data.stage} · ${stageNames[data.stage]}`;
  $('evidence-state').textContent = data.output.status.replaceAll('_', ' ');
  $('evidence-summary').textContent = `Owner: ${data.agent} · Attempt: ${data.result?.attempt ?? '—'} · Timing: ${data.result?.startedAt || 'not recorded'} / ${data.result?.finishedAt || 'not recorded'} · Gate SHA-256: ${data.gateSha256 || 'unavailable'} · Actionable warnings: ${data.output.warnings.length} · Operating information: ${data.output.information?.length ?? 0} · Delivery limitations: ${data.output.limitations?.length ?? 0} (full text below)`;
  $('gate-detail').textContent = JSON.stringify({ output: data.output, nativeGate: data.gate }, null, 2);
  $('evidence-files').replaceChildren(...data.files.map(file => { const link = document.createElement('a'); link.href = file.url; link.textContent = `↓ ${file.path}`; link.setAttribute('download', ''); return link; }));
  $('review-status').textContent = data.review ? `${data.review.current ? 'Acknowledged' : 'STALE acknowledgement — gate changed'} · ${data.review.reviewer} · ${data.review.reviewedAt}\n${data.review.note}` : 'No acknowledgement recorded.';
  $('acknowledge').disabled = data.result?.status !== 'WARNING' || data.gate?.status !== 'WARNING' || data.result?.gateSha256 !== data.gateSha256 || Boolean(data.review);
}
$('review-form').addEventListener('submit', async event => {
  event.preventDefault();
  if (!selectedEvidence || selectedEvidence.runId !== $('runs').value || selectedEvidence.stage !== selectedStage || $('acknowledge').disabled || !confirm('Record warning acknowledgement only? Engineering gates and promotion eligibility remain unchanged.')) return;
  try {
    await api('/api/reviews', { runId: $('runs').value, stage: selectedStage, gateSha256: selectedEvidence.gateSha256, reviewer: $('reviewer').value, note: $('review-note').value });
    message('Warning acknowledgement recorded. Engineering gate unchanged.');
    await evidence();
  } catch (error) { message(error); }
});
async function detail() {
  if (!$('runs').value) return;
  const runId = $('runs').value, version = ++detailVersion;
  const data = await api(`/api/runs/${runId}`);
  if (version !== detailVersion || runId !== $('runs').value) return;
  $('status').textContent = `Supervisor: ${data.status?.status || 'not started'} • current stage: ${data.status?.stage ?? '—'} • dashboard worker: ${data.worker?.workerStatus || 'not launched by dashboard'}`;
  $('resume').disabled = !data.status || ['FAILED', 'BLOCKED', 'PREPARING'].includes(data.status.status) || data.worker?.workerStatus === 'RUNNING';
  const selectedStages = contracts.stages.filter(stage => !data.request || (stage.id >= data.request.startStage && stage.id <= data.request.endStage));
  const accepted = data.stages.filter(stage => ['PASSED', 'WARNING'].includes(stage.status)).length;
  const warnings = data.stages.filter(stage => stage.status === 'WARNING').length;
  $('accepted-stages').textContent = accepted;
  $('stage-denominator').textContent = ` / ${selectedStages.length}`;
  $('accepted-caption').textContent = data.request ? `Selected scope · stages ${data.request.startStage}–${data.request.endStage}` : 'Selected run outcomes';
  $('warning-count').textContent = warnings;
  $('run-state').textContent = ['RUNNING', 'PREPARING'].includes(data.status?.status) && data.activity !== 'ACTIVE' ? data.activity : data.status?.status || 'Not started';
  $('status').textContent += ` • Activity: ${data.activity}`;
  $('worker-state').textContent = `Worker · ${data.worker?.workerStatus || 'external execution'}`;
  $('progress-label').textContent = `${accepted} / ${selectedStages.length} accepted`;
  $('progress-fill').style.width = `${selectedStages.length ? accepted / selectedStages.length * 100 : 0}%`;
  $('progress').setAttribute('aria-valuemax', selectedStages.length);
  $('progress').setAttribute('aria-valuenow', accepted);
  const focusedStage = document.activeElement?.closest('.stage')?.dataset.stage;
  $('stages').replaceChildren();
  for (const stage of contracts.stages) {
    const outcome = data.stages.find(s => s.stage === stage.id);
    const outside = !selectedStages.some(s => s.id === stage.id);
    const state = outcome?.status || (outside ? 'OUTSIDE' : data.status?.status === 'RUNNING' && data.activity === 'ACTIVE' && data.status.stage === stage.id ? 'RUNNING' : 'PENDING');
    const node = document.createElement('button');
    node.type = 'button';
    node.dataset.stage = String(stage.id);
    node.className = `stage ${state}`;
    node.setAttribute('aria-pressed', String(stage.id === selectedStage));
    node.onclick = () => { selectedStage = stage.id; document.querySelectorAll('.stage').forEach(tile => tile.setAttribute('aria-pressed', String(tile === node))); evidence().catch(message); };
    node.title = `Stage ${stage.id}: ${stage.agent} — ${state === 'OUTSIDE' ? 'Not executed in this range' : state}`;
    const top = document.createElement('div'); top.className = 'stage-top';
    const number = document.createElement('span'); number.className = 'stage-number'; number.textContent = String(stage.id).padStart(2, '0');
    const icon = document.createElement('span'); icon.className = 'stage-icon'; icon.setAttribute('aria-hidden', 'true'); icon.textContent = ({ PASSED: '✓', WARNING: '△', FAILED: '×', RUNNING: '◉' })[state] || '○';
    top.append(number, icon);
    const name = document.createElement('span'); name.className = 'stage-name'; name.textContent = stageNames[stage.id];
    const badge = document.createElement('span'); badge.className = 'stage-outcome'; badge.textContent = state === 'OUTSIDE' ? 'Outside range' : state.toLowerCase();
    node.append(top, name, badge);
    $('stages').append(node);
  }
  if (focusedStage) document.querySelector(`.stage[data-stage="${focusedStage}"]`)?.focus({ preventScroll: true });
  await Promise.all([log(), evidence(), changePlan(), freshImpact()]);
}
function refresh() {
  if (!refreshPending) refreshPending = refreshRuns().finally(() => { refreshPending = null; });
  return refreshPending;
}
async function refreshRuns() {
  const runs = await api('/api/runs');
  const previous = $('runs').value;
  $('total-runs').textContent = runs.length;
  $('runs').replaceChildren(...runs.map(run => { const option = document.createElement('option'); option.value = run.runId; option.textContent = `${run.runId} — ${run.status?.status || run.worker?.workerStatus || 'unknown'}`; return option; }));
  if (runs.some(run => run.runId === previous)) $('runs').value = previous;
  else {
    const completed = runs.filter(run => run.status?.status === 'COMPLETED');
    const initial = completed.find(run => run.request?.startStage === 0 && run.request?.endStage === 13) || completed.at(-1) || runs.at(-1);
    if (initial) $('runs').value = initial.runId;
  }
  await detail();
}
$('plan-form').addEventListener('submit', event => {
  event.preventDefault();
  const startStage = Number($('start').value), endStage = Number($('end').value);
  if (startStage > endStage) return message('Start stage must not exceed end stage.');
  plan = { mode: 'run', runId: $('run-id').value, startStage, endStage };
  $('plan').textContent = contracts.stages.filter(s => s.id >= startStage && s.id <= endStage).map(s => `${s.id}: ${s.agent}\n  ${s.entrypoint}`).join('\n');
  $('plan-count').textContent = `${endStage - startStage + 1} stage${endStage === startStage ? '' : 's'}`;
  $('execute').disabled = false;
});
$('plan-form').addEventListener('input', () => { plan = null; $('execute').disabled = true; $('plan-count').textContent = 'Preview required'; });
$('execute').onclick = async () => {
  if (launchBusy || !plan) return;
  const submission = { ...plan };
  if (!confirm(`Execute stages ${submission.startStage}–${submission.endStage} in a NEW isolated workspace? This manual run has no frozen change-driven approval.`)) return;
  launchBusy = true;
  plan = null;
  $('execute').disabled = true;
  try { await api('/api/jobs', submission); message('Manual job submitted.'); await refresh(); $('runs').value = submission.runId; $('log-stage').value = ''; await detail(); } catch (error) { message(error.status ? error : 'Submission outcome unknown — inspect the run before submitting again.'); }
  finally { launchBusy = false; }
};
$('resume').onclick = async () => {
  if (launchBusy || $('resume').disabled) return;
  const submission = { mode: 'resume', runId: $('runs').value };
  if (!confirm('Resume this existing checkpoint? The supervisor validates persisted hashes. Bound runs reuse their original approved snapshot and comparison baseline; they do not read or reseed live inputs.')) return;
  launchBusy = true;
  $('resume').disabled = true;
  try { await api('/api/jobs', submission); await refresh(); } catch (error) { message(error); }
  finally { launchBusy = false; }
};
$('refresh').onclick = () => refresh().catch(message);
$('runs').onchange = () => { invalidateApproval('Baseline selection changed — freeze a new preview'); detail().catch(message); };
$('load-log').onclick = () => log().catch(message);
$('log-stage').onchange = () => log().catch(message);
async function init() {
  token = (await api('/api/session')).token;
  contracts = await api('/api/plan');
  for (let i = 0; i <= 13; i++) { const option = document.createElement('option'); option.value = String(i); option.textContent = `Stage ${i}, attempt 0`; $('log-stage').append(option); }
  $('run-id').value = `WEB-${Date.now()}`;
  $('change-run-id').value = `CHANGE-${Date.now()}`;
  await refresh();
  setInterval(() => refresh().catch(message), 4000);
}
init().catch(message);
