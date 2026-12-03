import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { captureSourceManifest, fingerprintPlan, verifyPreparedWorkspace } from './source-binding.mjs';

const repo = fileURLToPath(new URL('..', import.meta.url));
const git = (cwd, args) => execFileSync('git', ['-C', cwd, ...args], { stdio: 'pipe', env: { ...process.env, GIT_LFS_SKIP_SMUDGE: '1' } });
function fixture(root) {
  const source = path.join(root, 'source');
  fs.mkdirSync(path.join(source, 'agents'), { recursive: true });
  fs.copyFileSync(path.join(repo, 'agents/stage_contracts.json'), path.join(source, 'agents/stage_contracts.json'));
  fs.writeFileSync(path.join(source, 'input.txt'), 'approved bytes\n');
  git(source, ['init', '-q']);
  git(source, ['fetch', '--quiet', '--no-tags', repo, 'HEAD']);
  git(source, ['reset', '--quiet', '--mixed', 'FETCH_HEAD']);
  return source;
}
function mirror(root, source, manifest) {
  const workspace = path.join(root, 'workspace');
  execFileSync('git', ['clone', '--quiet', '--no-hardlinks', source, workspace], { env: { ...process.env, GIT_LFS_SKIP_SMUDGE: '1' } });
  for (const entry of manifest.entries) {
    const target = path.join(workspace, entry.path);
    if (entry.status === 'deleted') fs.rmSync(target, { force: true });
    else { fs.mkdirSync(path.dirname(target), { recursive: true }); fs.copyFileSync(path.join(source, entry.path), target); fs.chmodSync(target, entry.mode === '100755' ? 0o755 : 0o644); }
  }
  return workspace;
}
test('canonical plans and exact overlays bind bytes, HEAD, deletions and executable modes', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rasp-binding-'));
  try {
    const source = fixture(root);
    fs.chmodSync(path.join(source, 'input.txt'), 0o755);
    const manifest = captureSourceManifest(source);
    assert(manifest.entries.some(entry => entry.status === 'deleted'));
    assert.equal(manifest.entries.find(entry => entry.path === 'input.txt').mode, '100755');
    assert.equal(fingerprintPlan({ b: 2, a: { d: 3, c: 1 } }), fingerprintPlan({ a: { c: 1, d: 3 }, b: 2 }));
    const workspace = mirror(root, source, manifest);
    assert.equal(verifyPreparedWorkspace(workspace, { sourceSnapshot: manifest }), true);
    fs.chmodSync(path.join(workspace, 'input.txt'), 0o644);
    assert.throws(() => verifyPreparedWorkspace(workspace, { sourceSnapshot: manifest }), /does not match/);
    fs.chmodSync(path.join(workspace, 'input.txt'), 0o755);
    fs.writeFileSync(path.join(workspace, 'input.txt'), 'changed during copy');
    assert.throws(() => verifyPreparedWorkspace(workspace, { sourceSnapshot: manifest }), /does not match/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});
test('bound snapshots reject symlinks, special files and corrupt manifests', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rasp-binding-'));
  try {
    const source = fixture(root), manifest = captureSourceManifest(source);
    fs.symlinkSync('input.txt', path.join(source, 'link.txt'));
    assert.throws(() => captureSourceManifest(source), /Symlink/);
    fs.unlinkSync(path.join(source, 'link.txt'));
    execFileSync('mkfifo', [path.join(source, 'fifo')]);
    assert.throws(() => captureSourceManifest(source), /Special file/);
    fs.unlinkSync(path.join(source, 'fifo'));
    assert.throws(() => verifyPreparedWorkspace(source, { sourceSnapshot: { ...manifest, head: 'tampered' } }), /checksum/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});
