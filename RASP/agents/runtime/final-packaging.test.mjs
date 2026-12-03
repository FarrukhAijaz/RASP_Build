import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';

// These fake gates test packaging/reporting only, not native model validation.
function fixture(t, { warning = false, sourceChange = '', failed = false } = {}) {
  const root = mkdtempSync(join(tmpdir(), 'rasp-warning-packaging-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const repo = join(root, 'workspace'), bin = join(root, 'bin');
  mkdirSync(bin, { recursive: true });
  const write = (path, content) => {
    const file = join(repo, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, typeof content === 'string' ? content : JSON.stringify(content));
  };
  const digest = content => createHash('sha256').update(content).digest('hex');
  const model = 'Disposable packaging fixture, not a Simulink model.\n';
  const requirements = 'Disposable packaging fixture requirement.\n';
  const source = '/* Disposable packaging fixture source. */\n';
  write('model/fixture.slx', model);
  write('requirements/requirements.txt', requirements);
  write('requirements/requirements_manifest.json', { sourceHash: digest(requirements), requirementCount: 1 });
  write('generated_code/fixture/source/iacc_dtc_manager.c', source);
  write('generated_code/fixture/code_generation_manifest.json', [{ files: [{ path: 'source/iacc_dtc_manager.c', sha256: digest(source) }] }]);
  const metrics = { scope: 'ALL', passed: 1, testsTotal: 1, failed: 0, requirementsVerified: 1, requirements: 1,
    signalsDifferent: 0, cyclesCompared: 1, untraced: 0, brokenLinks: 0, orphanLinks: 0, traced: 1, failedChecks: 0, warningChecks: 0 };
  for (let stage = 4; stage <= 12; stage++) {
    const name = stage === 5 ? 'traceability_status' : `stage${stage}_status`;
    write(`artifacts/stage${stage}/${name}.json`, {
      stage: `FIXTURE_STAGE_${stage}`, status: failed && stage === 6 ? 'FAILED' : warning && stage === 4 ? 'WARNING' : 'PASSED',
      errors: failed && stage === 6 ? ['Fixture model error'] : [], warnings: warning && stage === 4 ? ['Unresolved signal range'] : [],
      information: ['Explicit operating policy'], limitations: ['Host-only qualification'], metrics,
      modelFile: 'model/fixture.slx', modelFileSha256: digest(model), codePackage: 'generated_code/fixture'
    });
  }
  write('artifacts/stage10/mil_test_results.json', { modelFileSha256: digest(model) });
  write('artifacts/stage12/sil_test_results.json', { modelFileSha256: digest(model) });
  write('artifacts/stage12/mil_sil_comparison.json', { problems: [], signals: [{ status: 'EQUIVALENT' }], codeComparison: [{ status: 'IDENTICAL' }] });
  write('artifacts/stage7/auto_correction_log.json', { approvedFixesApplied: 0, entries: [] });
  const reports = ['stage0_initial_project', 'stage1_requirements_ingestion', 'stage2_requirements_import',
    'stage2_requirement_change', 'stage3_requirements_quality', 'stage4_model_structure', 'stage5_traceability_matrix',
    'stage6_autosar_mapping', 'stage7_model_advisor', 'stage8_test_input_validation', 'stage9_test_suite',
    'stage10_mil', 'stage11_code_generation', 'stage12_sil', 'stage12_mil_sil_equivalence'];
  for (const report of reports) write(`reports/${report}_report.md`.replace('traceability_matrix_report', 'traceability_matrix'), '# Fixture\nOverall Status: PASSED\n');
  write('tests/test_results/mil_results.mldatx', 'fixture');
  write('tests/test_results/sil_results.mldatx', 'fixture');
  const script = 'pipeline/stage13_final_reporting_and_artifact_packaging/run_final_packaging.sh';
  write(script, readFileSync(new URL('../../pipeline/stage13_final_reporting_and_artifact_packaging/run_final_packaging.sh', import.meta.url), 'utf8'));
  writeFileSync(join(bin, 'git'), '#!/usr/bin/env bash\nset -eu\ncase "$1" in\n  rev-parse|log) printf "%s\\n" "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";;\n  status) printf "%s\\n" "${RASP_TEST_SOURCE_CHANGE:-}";;\n  ls-files) find . -type f -printf "%P\\n";;\n  *) exit 2;;\nesac\n', { mode: 0o755 });
  const run = () => execFileSync('bash', [join(repo, script)], {
    cwd: repo, env: { ...process.env, PATH: `${bin}:${process.env.PATH}`, RASP_RUN_ID: 'WARNING-FIXTURE',
      RASP_ARTIFACT_DIR: join(root, 'publication'), RASP_TEST_SOURCE_CHANGE: sourceChange }, timeout: 60000, encoding: 'utf8'
  });
  const status = () => JSON.parse(readFileSync(join(repo, 'artifacts/stage13/stage13_status.json'), 'utf8'));
  const manifest = () => JSON.parse(readFileSync(join(repo, 'artifacts/stage13/delivery_manifest.json'), 'utf8'));
  return { repo, run, status, manifest };
}

test('clean packaging passes while retaining information and delivery boundaries', t => {
  const f = fixture(t);
  f.run();
  assert.equal(f.status().status, 'PASSED');
  assert.equal(f.manifest().pipelineStatus, 'PASSED');
  assert.deepEqual(f.status().warnings, []);
  assert.equal(f.status().limitations.length, 1);
  assert.equal(f.status().information.length, 2);
  const report = readFileSync(join(f.repo, 'reports/stage13_warning_exception_report.md'), 'utf8');
  assert.match(report, /Actionable Warnings\n\nNone/);
  assert.match(report, /Operating Information\n\n- Explicit operating policy/);
  assert.match(report, /Delivery Limitations\n\n- Host-only qualification/);
});

test('upstream engineering warnings remain in packaging status and report', t => {
  const f = fixture(t, { warning: true });
  f.run();
  assert.equal(f.status().status, 'WARNING');
  assert.equal(f.manifest().pipelineStatus, 'WARNING');
  assert.match(f.status().warnings[0], /Upstream stages/);
  assert.match(readFileSync(join(f.repo, 'reports/stage13_warning_exception_report.md'), 'utf8'), /Unresolved signal range/);
});

test('packaging source edits remain dirty provenance, not excluded generated output', t => {
  const change = ' M pipeline/stage13_final_reporting_and_artifact_packaging/run_final_packaging.sh';
  const f = fixture(t, { sourceChange: change });
  f.run();
  assert.equal(f.status().status, 'WARNING');
  assert.equal(f.manifest().pipelineStatus, 'WARNING');
  assert.deepEqual(f.manifest().sourceChanges, [change]);
  assert.match(f.status().warnings[0], /Working-tree changes/);
});

test('a native error still fails packaging before publication', t => {
  const f = fixture(t, { failed: true });
  assert.throws(f.run);
  assert.equal(f.status().status, 'FAILED');
  assert.equal(f.status().metrics, undefined);
});
