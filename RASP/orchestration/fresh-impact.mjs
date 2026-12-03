import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { fingerprintPlan } from './source-binding.mjs';

const hash = bytes => createHash('sha256').update(bytes).digest('hex');
export const impactArtifacts = ['requirements/requirements_manifest.json', 'requirements/requirements.json', 'requirements/impact_analysis.json', 'requirements/requirements_baseline.json'];
const equal = (left, right) => fingerprintPlan(left) === fingerprintPlan(right);
const sorted = values => [...values].sort();

/** Validate fresh native impact without authorizing selective regression or functional edits. */
export function buildFreshImpact({ runId, binding, comparisonBaseline, manifest, requirements, impact, newBaseline, stageEvidence, artifactDigests, provenance, bindingSha256, impactBaselineSha256 } = {}) {
  const errors = [];
  const blocked = () => ({ schemaVersion: '1.0.0', runId, status: 'BLOCKED', resolved: false, changedIds: null, fullRegressionRequired: true, errors });
  if (!binding || !comparisonBaseline || !provenance) { errors.push('Owned approved comparison baseline and fresh producer capture are required; inherited artifacts are not fresh evidence.'); return blocked(); }
  if (provenance.runId !== runId || provenance.planFingerprint !== binding.planFingerprint || provenance.bindingSha256 !== bindingSha256 || provenance.impactBaselineSha256 !== impactBaselineSha256 || !equal(comparisonBaseline, { sourceHash: binding.comparisonBaseline?.sourceHash, requirements: binding.comparisonBaseline?.requirements })) errors.push('Capture ownership or approved comparison baseline mismatch.');
  if (!binding.planPayload || fingerprintPlan(binding.planPayload) !== binding.planFingerprint || !equal(binding.sourceSnapshot, binding.planPayload.sourceSnapshot) || !equal(binding.comparisonBaseline ?? null, binding.planPayload.comparisonBaseline ?? null)) errors.push('Binding is not the fingerprinted execution plan.');
  const source = binding.sourceSnapshot?.entries?.find(entry => entry.path === manifest?.sourceRelPath);
  if (!manifest || manifest.sourceHashAlgorithm !== 'SHA-256' || manifest.parserVersion !== '1.0.0' || manifest.sourceRelPath !== binding.planPayload?.detection?.sourcePath || source?.status !== 'file' || source.sha256 !== manifest.sourceHash || impact?.sourceHash !== manifest.sourceHash || newBaseline?.sourceHash !== manifest.sourceHash) errors.push('Fresh source manifest and analysis source do not match the approved snapshot.');
  for (let stage = 0; stage <= 3; stage++) {
    const evidence = stageEvidence?.find(item => item.stage === stage);
    const captured = provenance.stages?.find(item => item.stage === stage);
    if (!evidence || evidence.runId !== runId || evidence.output?.evidence?.integrity !== 'VERIFIED' || evidence.result?.attempt !== 0 || !['PASSED', 'WARNING'].includes(evidence.result?.status) || !/^[a-f0-9]{64}$/.test(evidence.gateSha256 ?? '') || !captured || !equal(captured.result, evidence.result) || captured.gateSha256 !== evidence.gateSha256) errors.push(`Stage ${stage} lacks accepted executed native gate ownership.`);
  }
  for (const file of impactArtifacts) if (!/^[a-f0-9]{64}$/.test(artifactDigests?.[file] ?? '') || artifactDigests[file] !== provenance.artifactDigests?.[file]) errors.push(`Artifact capture is missing or changed: ${file}`);
  if (!equal(provenance.freshArtifacts, impactArtifacts.filter(file => !file.endsWith('requirements_baseline.json')))) errors.push('Fresh artifact production was not recorded after removal of inherited outputs.');
  if (!Array.isArray(requirements) || !Array.isArray(comparisonBaseline.requirements) || !Array.isArray(newBaseline?.requirements)) { errors.push('Invalid native requirement inventories.'); return blocked(); }
  const old = new Map(), current = new Map();
  for (const item of comparisonBaseline.requirements) {
    if (typeof item?.id !== 'string' || !item.id || !/^[a-f0-9]{64}$/.test(item.contentHash ?? '') || old.has(item.id)) errors.push('Invalid or duplicate baseline requirement.');
    else old.set(item.id, item.contentHash);
  }
  for (const item of requirements) {
    if (typeof item?.RequirementID !== 'string' || !item.RequirementID || typeof item.Title !== 'string' || typeof item.Description !== 'string' || current.has(item.RequirementID)) errors.push('Invalid or duplicate ingested requirement.');
    else current.set(item.RequirementID, hash(Buffer.from(`${item.Title}|${item.Description}`, 'utf8')));
  }
  const addedIds = sorted([...current.keys()].filter(id => !old.has(id)));
  const modifiedIds = sorted([...current.keys()].filter(id => old.has(id) && old.get(id) !== current.get(id)));
  const unchangedIds = sorted([...current.keys()].filter(id => old.get(id) === current.get(id)));
  const deletedIds = sorted([...old.keys()].filter(id => !current.has(id)));
  for (const [name, expected] of Object.entries({ addedIds, modifiedIds, unchangedIds, deletedIds })) if (!Array.isArray(impact?.[name]) || !equal(sorted(impact[name]), expected)) errors.push(`Native ${name} contradicts recomputed content hashes.`);
  if (!Array.isArray(impact?.impactedRequirementIds) || !equal(sorted(impact.impactedRequirementIds), sorted([...addedIds, ...modifiedIds]))) errors.push('Native impactedRequirementIds contradicts added and modified IDs.');
  if (newBaseline.requirements.some(item => typeof item?.id !== 'string' || !/^[a-f0-9]{64}$/.test(item.contentHash ?? ''))) { errors.push('Invalid new native baseline entries.'); return blocked(); }
  const normalized = items => [...items].map(({ id, contentHash }) => ({ id, contentHash })).sort((a, b) => a.id.localeCompare(b.id));
  if (!equal(normalized(newBaseline.requirements), normalized([...current].map(([id, contentHash]) => ({ id, contentHash })))) || manifest.requirementCount !== current.size) errors.push('New native baseline or manifest count contradicts ingested requirements.');
  if (impact.sourceHashChangedSincePreviousRun !== (comparisonBaseline.sourceHash !== manifest.sourceHash)) errors.push('Native source-change flag contradicts the approved comparison baseline.');
  if (errors.length) return blocked();
  return { schemaVersion: '1.0.0', runId, status: 'VERIFIED', resolved: true, addedIds, modifiedIds, deletedIds, unchangedIds, changedIds: sorted([...addedIds, ...modifiedIds, ...deletedIds]), fullRegressionRequired: true, errors, warnings: ['Block-ordinal IDs and context/metadata changes can escape Title|Description deltas; empty changed IDs do not prove absence of functional impact.'], approvalBoundary: 'ANALYSIS_ONLY' };
}

function readBytes(base, name) {
  const file = path.resolve(base, name);
  const relative = path.relative(base, file);
  if (relative.startsWith('..') || path.isAbsolute(relative)) throw new Error('Unsafe impact path');
  let parent = base;
  for (const part of relative.split(path.sep)) { parent = path.join(parent, part); if (fs.lstatSync(parent).isSymbolicLink()) throw new Error('Impact evidence symlinks are not allowed'); }
  const stat = fs.statSync(file);
  if (!stat.isFile() || stat.size > 1048576) throw new Error('Invalid or oversized impact evidence');
  return fs.readFileSync(file);
}

/** Producer-side removal prevents inherited JSON from masquerading as a new ingestion. */
export function prepareFreshArtifacts(workspace, runDir, stage) {
  const files = stage === 1 ? impactArtifacts.slice(0, 2) : stage === 3 ? [impactArtifacts[2]] : [];
  if (stage === 3 && hash(readBytes(workspace, impactArtifacts[3])) !== hash(readBytes(runDir, 'impact-baseline.json'))) throw new Error('Comparison baseline changed before native Stage 3 analysis');
  for (const name of files) {
    const file = path.join(workspace, name);
    if (fs.existsSync(file)) { readBytes(workspace, name); fs.unlinkSync(file); }
  }
  if (files.length) fs.writeFileSync(path.join(runDir, `impact-stage-${stage}-prepared.json`), JSON.stringify({ runId: path.basename(runDir), files }), { flag: 'wx', mode: 0o400 });
}

/** Seal provenance only after the supervisor accepts all four newly executed native gates. */
export function captureFreshImpact(workspace, runDir) {
  const bindingBytes = readBytes(runDir, 'execution-binding.json');
  const binding = JSON.parse(bindingBytes);
  const contracts = JSON.parse(readBytes(runDir, 'stage_contracts.json'));
  const stages = [0, 1, 2, 3].map(stage => {
    const result = JSON.parse(readBytes(runDir, `stage-${stage}-result.json`));
    const gate = contracts.stages.find(item => item.id === stage).gate;
    return { stage, result, gateSha256: hash(readBytes(workspace, gate)) };
  });
  const freshArtifacts = [1, 3].flatMap(stage => {
    const preparation = JSON.parse(readBytes(runDir, `impact-stage-${stage}-prepared.json`));
    if (preparation.runId !== path.basename(runDir)) throw new Error('Fresh artifact preparation belongs to another run');
    return preparation.files;
  });
  const artifactDigests = Object.fromEntries(impactArtifacts.map(file => [file, hash(readBytes(workspace, file))]));
  const provenance = { schemaVersion: '1.0.0', runId: path.basename(runDir), planFingerprint: binding.planFingerprint, bindingSha256: hash(bindingBytes), impactBaselineSha256: hash(readBytes(runDir, 'impact-baseline.json')), freshArtifacts, artifactDigests, stages };
  fs.writeFileSync(path.join(runDir, 'fresh-impact-provenance.json'), JSON.stringify(provenance, null, 2), { flag: 'wx', mode: 0o400 });
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [command, workspace, runDir, stage] = process.argv.slice(2);
    if (command === 'prepare') prepareFreshArtifacts(workspace, runDir, Number(stage));
    else if (command === 'capture') captureFreshImpact(workspace, runDir);
    else throw new Error('Expected prepare or capture');
  } catch (error) { console.error(`Fresh impact capture rejected: ${error.message}`); process.exitCode = 1; }
}
