import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';

export const READ_LIMIT = 1024 * 1024;
export const DOWNLOAD_LIMIT = 256 * 1024 * 1024;
const MAX_FILES = 80;
const textExtensions = new Set(['.json', '.md', '.txt', '.csv']);
const downloadExtensions = new Set([...textExtensions, '.html', '.mldatx', '.slreqx', '.slmx', '.mat', '.pdf', '.zip']);

// Reject every symlink component, not just the final file. Opened descriptors
// are checked too; this is not an OS sandbox against concurrent local mutation.
export function safePath(base, relative) {
  if (typeof relative !== 'string' || !relative || relative.length > 512 || relative.includes('\\') || relative.includes('\0') || path.isAbsolute(relative)) throw new Error('Invalid evidence path');
  const parts = relative.split('/');
  if (parts.some(p => !p || p === '.' || p === '..')) throw new Error('Invalid evidence path');
  let target = base;
  for (const part of parts) {
    target = path.join(target, part);
    try { if (fs.lstatSync(target).isSymbolicLink()) throw new Error('Symlinks are not allowed'); }
    catch (error) { if (error.code !== 'ENOENT') throw error; }
  }
  return target;
}
export function openBounded(base, relative, limit = READ_LIMIT) {
  const file = safePath(base, relative);
  const fd = fs.openSync(file, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW | fs.constants.O_NONBLOCK);
  try {
    const stat = fs.fstatSync(fd);
    if (!stat.isFile() || stat.size > limit) throw new Error('Invalid or oversized evidence');
    const resolved = fs.realpathSync(`/proc/self/fd/${fd}`);
    const actualBase = fs.realpathSync(base);
    if (resolved !== file || !resolved.startsWith(`${actualBase}${path.sep}`)) throw new Error('Evidence escaped its root');
    safePath(base, relative);
    return { fd, size: stat.size };
  } catch (error) { fs.closeSync(fd); throw error; }
}
export function boundedText(base, relative) {
  const { fd } = openBounded(base, relative);
  try {
    const buffer = Buffer.alloc(READ_LIMIT + 1);
    const length = fs.readSync(fd, buffer, 0, buffer.length, 0);
    if (length > READ_LIMIT) throw new Error('Oversized evidence');
    return buffer.subarray(0, length).toString('utf8');
  } finally { fs.closeSync(fd); }
}
export function executionState(dir, persisted) {
  if (persisted?.status !== 'RUNNING') return { status: persisted?.status || 'UNKNOWN', activity: 'not-applicable' };
  let fd;
  try {
    const file = safePath(dir, 'lock');
    fd = fs.openSync(file, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW | fs.constants.O_NONBLOCK);
    if (!fs.fstatSync(fd).isFile()) throw new Error('Invalid lock');
    const probe = spawnSync('flock', ['--exclusive', '--nonblock', '--conflict-exit-code', '73', '3'], { stdio: ['ignore', 'ignore', 'ignore', fd], timeout: 1000 });
    if (!probe.error && probe.status === 73) return { status: 'RUNNING', activity: 'lock-held' };
    if (!probe.error && probe.status === 0) return { status: 'INTERRUPTED', activity: 'lock-free' };
  } catch { /* Missing lock/tool or inaccessible lock is indeterminate. */ }
  finally { if (fd !== undefined) fs.closeSync(fd); }
  return { status: 'UNKNOWN', activity: 'indeterminate', persistedStatus: 'RUNNING' };
}
function allowed(relative) {
  if (relative.startsWith('publication/')) return /^publication\/[A-Za-z0-9_.-]+\.tar\.gz$/.test(relative);
  if (!/^workspace\/(?:reports\/|artifacts\/|tests\/test_results\/)/.test(relative)) return false;
  return downloadExtensions.has(path.extname(relative).toLowerCase());
}
export function stageEvidence(dir, stage, contract, result) {
  const files = new Map();
  let truncated = false;
  const issues = [];
  const add = (relative, kind = 'artifact', special = false) => {
    if (!special && !allowed(relative)) return;
    if (files.has(relative)) return;
    if (files.size >= MAX_FILES) { truncated = true; return; }
    try {
      const { fd, size } = openBounded(dir, relative, DOWNLOAD_LIMIT);
      fs.closeSync(fd);
      files.set(relative, { file: relative, kind, size, readable: size <= READ_LIMIT && (special || textExtensions.has(path.extname(relative).toLowerCase())) });
    } catch (error) { if (error.code !== 'ENOENT') issues.push('An evidence file was unavailable, unsafe or oversized.'); }
  };
  const gateFile = result?.status === 'FAILED' && Number.isInteger(result.attempt) && result.attempt >= 0 && result.attempt <= 1
    ? `stage-${stage}-attempt-${result.attempt}-failed-gate` : `workspace/${contract.gate}`;
  add(gateFile, 'native-gate', gateFile.startsWith('stage-'));
  let gate = null, gateSha256 = null;
  try {
    const text = boundedText(dir, gateFile);
    gateSha256 = createHash('sha256').update(text).digest('hex');
    if (contract.gateKind === 'json') {
      const native = JSON.parse(text);
      gate = { status: native.status ?? null, warnings: native.warnings ?? [], errors: native.errors ?? [], metrics: native.metrics ?? null };
      for (const key of ['startedAt', 'finishedAt', 'timestamp', 'durationSeconds', 'elapsedSeconds', 'timings']) if (native[key] !== undefined) gate[key] = native[key];
      if (Array.isArray(native.artifacts)) for (const artifact of native.artifacts) if (typeof artifact === 'string') add(`workspace/${artifact}`);
    } else {
      const statusText = text.split(/\r?\n/).find(line => /^## Overall Status:/.test(line)) || null;
      gate = { status: statusText?.replace(/^## Overall Status:\s*/, '') || null, statusText, text };
    }
  } catch (error) { if (error.code !== 'ENOENT') issues.push('Native gate could not be read as bounded JSON/text.'); }
  let inspected = 0;
  const scan = (relative, accept, depth = 0) => {
    if (depth > 5 || inspected >= 1000 || files.size >= MAX_FILES) { truncated = true; return; }
    try {
      const directory = safePath(dir, relative);
      if (!fs.existsSync(directory)) return;
      for (const entry of fs.readdirSync(directory, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
        if (++inspected > 1000 || files.size >= MAX_FILES) { truncated = true; break; }
        if (entry.isSymbolicLink()) continue;
        const child = `${relative}/${entry.name}`;
        if (entry.isDirectory()) scan(child, accept, depth + 1);
        else if (entry.isFile() && accept(child, entry.name)) add(child, relative.startsWith('publication') ? 'publication-archive' : 'artifact');
      }
    } catch { issues.push('An evidence directory was unavailable or unsafe.'); }
  };
  const prefix = new RegExp(`^stage${stage}(?:[_ .-])`);
  scan('workspace/reports', (_, name) => prefix.test(name));
  scan(`workspace/artifacts/stage${stage}`, () => true);
  scan('workspace/tests/test_results', (_, name) => prefix.test(name));
  if (stage === 13) scan('publication', relative => allowed(relative));
  return { stage, result: result || null, gate, gateSha256, gateMatchesResult: result?.gateSha256 ? result.gateSha256 === gateSha256 : null, files: [...files.values()], truncated, issues: [...new Set(issues)] };
}
