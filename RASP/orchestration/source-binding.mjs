import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { constants, closeSync, fstatSync, lstatSync, openSync, readFileSync, writeFileSync, mkdirSync, existsSync, readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const canonical = value => {
  if (value === null || typeof value !== 'object') return JSON.stringify(value);
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  return `{${Object.keys(value).sort().map(key => `${JSON.stringify(key)}:${canonical(value[key])}`).join(',')}}`;
};

export function fingerprintPlan(payload) {
  return sha256(canonical(payload));
}

const git = (repo, args) => execFileSync('git', ['-C', repo, ...args], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, env: { ...process.env, GIT_PAGER: 'cat', GIT_OPTIONAL_LOCKS: '0' } });
const excluded = name => name === '.git' || name.startsWith('.git/') || name === 'slprj' || name.startsWith('slprj/') || name.endsWith('.slxc');

function regularFile(file) {
  const absolute = path.resolve(file);
  // O_NOFOLLOW protects the leaf; reject symlinks in parent directories too.
  let parent = path.parse(absolute).root;
  for (const segment of absolute.slice(parent.length).split(path.sep)) {
    parent = path.join(parent, segment);
    const stat = lstatSync(parent);
    if (stat.isSymbolicLink()) throw new Error(`Symlink is not permitted in a bound snapshot: ${file}`);
  }
  const fd = openSync(absolute, constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK);
  try {
    const before = fstatSync(fd);
    if (!before.isFile()) throw new Error(`Special file is not permitted in a bound snapshot: ${file}`);
    const bytes = readFileSync(fd);
    const after = fstatSync(fd);
    if (before.size !== after.size || before.mtimeMs !== after.mtimeMs || before.ctimeMs !== after.ctimeMs) throw new Error(`File changed during snapshot capture: ${file}`);
    return { bytes, mode: after.mode & 0o111 ? '100755' : '100644' };
  } finally { closeSync(fd); }
}

function rejectSpecialInputs(repo, relative = '') {
  for (const name of readdirSync(path.join(repo, relative))) {
    const entry = relative ? `${relative}/${name}` : name;
    if (excluded(entry)) continue;
    const stat = lstatSync(path.join(repo, entry));
    if (stat.isFile()) continue;
    try { git(repo, ['check-ignore', '-q', '--', entry]); continue; }
    catch (error) { if (error.status !== 1) throw error; }
    if (stat.isDirectory()) rejectSpecialInputs(repo, entry);
    else throw new Error(`Special file or Symlink is not permitted in a bound snapshot: ${entry}`);
  }
}

/** Manifest the exact local overlay, including tracked deletions and executable bits. */
export function captureSourceManifest(repo) {
  const head = git(repo, ['rev-parse', 'HEAD']).trim();
  rejectSpecialInputs(repo);
  const tracked = new Set([...git(repo, ['ls-tree', '-r', '--name-only', '-z', 'HEAD']).split('\0'), ...git(repo, ['ls-files', '--cached', '-z']).split('\0')].filter(Boolean));
  const names = [...new Set([...tracked, ...git(repo, ['ls-files', '--others', '--exclude-standard', '-z']).split('\0').filter(Boolean)])].filter(name => !excluded(name)).sort();
  const entries = names.map(name => {
    if (path.isAbsolute(name) || name.split('/').includes('..')) throw new Error('Unsafe snapshot path');
    try {
      const { bytes, mode } = regularFile(path.join(repo, name));
      return { path: name, status: 'file', sha256: sha256(bytes), mode };
    } catch (error) {
      if (error.code === 'ENOENT' && tracked.has(name)) return { path: name, status: 'deleted' };
      throw error;
    }
  });
  if (head !== git(repo, ['rev-parse', 'HEAD']).trim()) throw new Error('Git HEAD changed during snapshot capture');
  const contracts = entries.find(entry => entry.path === 'agents/stage_contracts.json');
  if (contracts?.status !== 'file') throw new Error('Execution contracts are missing');
  const manifest = { schemaVersion: '1.0.0', head, contractsSha256: contracts.sha256, entries };
  return { ...manifest, manifestSha256: fingerprintPlan(manifest) };
}

export function verifyPreparedWorkspace(workspace, binding) {
  const expected = binding?.sourceSnapshot;
  if (!expected || expected.schemaVersion !== '1.0.0') throw new Error('Source snapshot binding is missing or unsupported');
  const { manifestSha256, ...manifest } = expected;
  if (manifestSha256 !== fingerprintPlan(manifest)) throw new Error('Source snapshot manifest checksum is invalid');
  const actual = captureSourceManifest(workspace);
  if (canonical(actual) !== canonical(expected)) throw new Error('Prepared workspace does not match the approved source snapshot');
  return true;
}

function validateBinding(binding, start, end) {
  if (binding?.schemaVersion !== '1.0.0' || typeof binding.planId !== 'string' || !binding.planId ||
      !/^[a-f0-9]{64}$/.test(binding.planFingerprint ?? '') || typeof binding.baselineRunId !== 'string' || !binding.baselineRunId || typeof binding.release !== 'boolean' ||
      binding.approval?.decision !== 'EXECUTE_ISOLATED_ONLY' || typeof binding.approval.reviewer !== 'string' || !binding.approval.reviewer.trim() ||
      typeof binding.approval.note !== 'string' || !Number.isFinite(Date.parse(binding.approval.approvedAt))) throw new Error('Invalid execution binding or approval');
  if (!binding.planPayload || fingerprintPlan(binding.planPayload) !== binding.planFingerprint ||
      binding.planPayload.planId !== binding.planId || binding.planPayload.baselineRunId !== binding.baselineRunId ||
      binding.planPayload.release !== binding.release || canonical(binding.planPayload.sourceSnapshot) !== canonical(binding.sourceSnapshot) ||
      canonical(binding.planPayload.comparisonBaseline ?? null) !== canonical(binding.comparisonBaseline ?? null)) throw new Error('Execution binding differs from the fingerprinted plan');
  if (start !== 0 || end !== 13 || !Array.isArray(binding.proposedStages) || canonical(binding.proposedStages) !== canonical(binding.planPayload.proposedStages) || canonical(binding.proposedStages) !== canonical(Array.from({ length: 14 }, (_, index) => index))) throw new Error('Execution stages differ from the approved full-regression plan');
  if (!Array.isArray(binding.sourceSnapshot?.entries) || binding.sourceSnapshot.entries.some(entry => typeof entry.path !== 'string' || !entry.path || path.isAbsolute(entry.path) || entry.path.split('/').some(part => !part || part === '.' || part === '..') || excluded(entry.path))) throw new Error('Unsafe approved snapshot entries');
  if (binding.comparisonBaseline !== undefined && (!/^[a-f0-9]{64}$/.test(binding.comparisonBaseline?.sourceHash ?? '') || !Array.isArray(binding.comparisonBaseline.requirements) ||
      binding.comparisonBaseline.requirements.some(item => typeof item?.id !== 'string' || !item.id || !/^[a-f0-9]{64}$/.test(item.contentHash ?? '')))) throw new Error('Invalid approved comparison baseline');
}

function exclusiveWrite(file, bytes) {
  writeFileSync(file, bytes, { flag: 'wx', mode: 0o400 });
}

function sealBinding(bindingFile, runDir, start, end) {
  const { bytes } = regularFile(bindingFile);
  const binding = JSON.parse(bytes);
  validateBinding(binding, start, end);
  exclusiveWrite(path.join(runDir, 'execution-binding.json'), bytes);
  return binding;
}

function preserveBaseline(workspace, runDir, binding) {
  const baselinePath = path.join(workspace, 'requirements/requirements_baseline.json');
  let baselineBytes;
  const comparisonBaselineAvailable = binding.comparisonBaseline !== undefined;
  let originalSha256 = null;
  try { originalSha256 = sha256(regularFile(baselinePath).bytes); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  if (comparisonBaselineAvailable) {
    baselineBytes = Buffer.from(`${canonical({ sourceHash: binding.comparisonBaseline.sourceHash, requirements: binding.comparisonBaseline.requirements })}\n`);
    mkdirSync(path.dirname(baselinePath), { recursive: true });
    if (existsSync(baselinePath)) regularFile(baselinePath);
    writeFileSync(baselinePath, baselineBytes, { mode: 0o644, flag: 'w' });
    if (sha256(regularFile(baselinePath).bytes) !== sha256(baselineBytes)) throw new Error('Approved baseline provisioning failed verification');
  } else {
    try { baselineBytes = regularFile(baselinePath).bytes; }
    catch (error) { if (error.code !== 'ENOENT') throw error; }
  }
  if (baselineBytes) exclusiveWrite(path.join(runDir, 'impact-baseline.json'), baselineBytes);
  return { planId: binding.planId, planFingerprint: binding.planFingerprint, baselineRunId: binding.baselineRunId, release: binding.release,
    sourceManifestSha256: binding.sourceSnapshot.manifestSha256, bindingSha256: sha256(regularFile(path.join(runDir, 'execution-binding.json')).bytes),
    impactBaselineSha256: baselineBytes ? sha256(baselineBytes) : null, comparisonBaselineAvailable, freshImpactAvailable: false,
    baselineProvisioning: comparisonBaselineAvailable ? { path: 'requirements/requirements_baseline.json', sha256: sha256(baselineBytes), originalSha256, verified: true } : null };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [command, first, second, start, end] = process.argv.slice(2);
    if (command === 'verify' && first && second) {
      verifyPreparedWorkspace(first, JSON.parse(regularFile(second).bytes));
    } else if (command === 'seal' && first && second && start !== undefined && end !== undefined) {
      sealBinding(first, second, Number(start), Number(end));
    } else if (command === 'baseline' && first && second) {
      const binding = JSON.parse(regularFile(path.join(second, 'execution-binding.json')).bytes);
      console.log(JSON.stringify(preserveBaseline(first, second, binding)));
    } else throw new Error('Usage: source-binding.mjs verify WORKSPACE BINDING_FILE | seal BINDING_FILE RUN_DIR START END | baseline WORKSPACE RUN_DIR');
  } catch (error) { console.error(`Source binding rejected: ${error.message}`); process.exitCode = 1; }
}
