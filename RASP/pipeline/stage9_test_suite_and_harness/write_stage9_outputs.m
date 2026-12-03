function artifacts = write_stage9_outputs(repoRoot, out)
%WRITE_STAGE9_OUTPUTS Write the Stage 9 manifest, traceability, harness report, status and report.
%   out fields: runId, generatedAt, status, modelFile, modelFileSha256, testFile, harness,
%   inputFiles, rows, checks, findings, warnings, errors, assumptions, logFile, metrics.

artifactDir = fullfile(repoRoot, "artifacts", "stage9");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end

manifestJson = fullfile(artifactDir, "test_suite_manifest.json");
traceJson = fullfile(artifactDir, "test_traceability.json");
traceCsv = fullfile(artifactDir, "test_traceability.csv");
harnessJson = fullfile(artifactDir, "harness_report.json");
statusJson = fullfile(artifactDir, "stage9_status.json");
reportMd = fullfile(reportDir, "stage9_test_suite_report.md");

failed = out.status == "FAILED";
writeJson(manifestJson, struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
    'modelFile', out.modelFile, 'modelFileSha256', out.modelFileSha256, 'testFile', out.testFile, ...
    'harness', out.harness, 'inputFiles', out.inputFiles, 'suites', out.suites, 'metrics', out.metrics, ...
    'checks', out.checks, 'findings', out.findings));
writeJson(harnessJson, struct('runId', out.runId, 'harness', out.harness, ...
    'compiled', ~any(arrayfun(@(c) c.id == "T9-07" && c.outcome == "fail", out.checks))));
writeJson(traceJson, struct('runId', out.runId, 'testFile', out.testFile, 'tests', out.rows));
if isempty(out.rows)
    T = table();
else
    T = struct2table(out.rows, "AsArray", true);
    T = convertvars(T, @isstring, @cellstr);
end
writetable(T, traceCsv);

artifacts = ["artifacts/stage9/test_suite_manifest.json", "artifacts/stage9/test_traceability.json", ...
    "artifacts/stage9/test_traceability.csv", "artifacts/stage9/harness_report.json", ...
    "artifacts/stage9/stage9_status.json", "reports/stage9_test_suite_report.md", ...
    string(relativePath(repoRoot, out.logFile))];
status = struct('runId', char(out.runId), 'stage', 'SIMULINK_TEST_SUITE_AND_HARNESS_CREATION', ...
    'status', char(out.status), 'errors', {cellstr(out.errors(:))'}, 'warnings', {cellstr(out.warnings(:))'}, ...
    'information', {cellstr(out.assumptions(:))'}, 'limitations', {{}}, ...
    'artifacts', {cellstr(artifacts(:))'}, 'metrics', out.metrics, 'nextStage', nextStage(failed));
writeJson(statusJson, status);

fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 9 Simulink Test Suite and Harness Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Model: `%s` (SHA-256 `%s`, unchanged by this run)\n", out.modelFile, out.modelFileSha256);
fprintf(fid, "- Test file: `%s`\n- Harness: `%s` (owner `%s`, file `%s`)\n", out.testFile, out.harness.name, out.harness.owner, out.harness.file);
m = out.metrics;
fprintf(fid, "- Suites: %d, test cases: %d, requirement links: %d, requirements covered: %d\n", ...
    m.suites, m.testCases, m.requirementLinks, m.requirementsCovered);
fprintf(fid, "- Checks: %d; errors: %d; warnings: %d\n\n", m.checks, m.errors, m.warnings);
fprintf(fid, "## Checks\n\n| Check | Description | Result | Errors | Warnings |\n|---|---|---|---|---|\n");
for c = out.checks(:)'
    fprintf(fid, "| `%s` | %s | %s | %d | %d |\n", c.id, c.title, upper(c.outcome), c.errors, c.warnings);
end
fprintf(fid, "\n## Findings\n\n");
if isempty(out.findings)
    fprintf(fid, "None.\n");
else
    for f = out.findings(:)'
        fprintf(fid, "- **%s** `%s` at `%s`: %s\n", upper(f.severity), f.check, f.location, f.message);
    end
end
fprintf(fid, "\n## Test Suites\n\n| Suite | Test cases |\n|---|---|\n");
for s = out.suites(:)'
    fprintf(fid, "| %s | %d |\n", s.name, s.testCases);
end
fprintf(fid, "\n## Test Traceability\n\n| Test ID | Requirement | Suite | Stop time (s) | Linked requirement | Assessment |\n|---|---|---|---|---|---|\n");
for r = out.rows(:)'
    fprintf(fid, "| %s | %s | %s | %.2f | %s | %s |\n", r.testId, r.requirementId, r.suite, r.stopTime, ...
        r.linkedRequirement, ternary(r.assessmentEnabled, "custom criteria", "NONE"));
end
fprintf(fid, "\n## Input Data\n\n");
for f = out.inputFiles(:)'
    fprintf(fid, "- `%s`: scenario %s, %d cycles\n", f.file, f.scenario, f.cycles);
end
fprintf(fid, "\n## Operating Information\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);
end

function next = nextStage(failed)
next = 'MODEL_IN_THE_LOOP_TESTING';
if failed, next = ''; end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end
