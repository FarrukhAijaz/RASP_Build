function artifacts = write_stage10_outputs(repoRoot, out)
%WRITE_STAGE10_OUTPUTS Write the MIL results, requirement status, diagnostics, simulation log, status and report.
%   out fields: runId, generatedAt, status, modelFile, modelFileSha256, testFile, resultsFile, config,
%   runSummary, results, requirements, ref, checks, findings, errors, warnings, assumptions, logFile, metrics.

artifactDir = fullfile(repoRoot, "artifacts", "stage10");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end

resultsJson = fullfile(artifactDir, "mil_test_results.json");
resultsCsv = fullfile(artifactDir, "mil_test_results.csv");
requirementJson = fullfile(artifactDir, "requirement_verification_status.json");
requirementCsv = fullfile(artifactDir, "requirement_verification_status.csv");
diagnosticsJson = fullfile(artifactDir, "failed_test_diagnostics.json");
simLogCsv = fullfile(artifactDir, "simulation_log.csv");
statusJson = fullfile(artifactDir, "stage10_status.json");
reportMd = fullfile(reportDir, "stage10_mil_report.md");

failed = out.status == "FAILED";
writeJson(resultsJson, struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
    'modelFile', out.modelFile, 'modelFileSha256', out.modelFileSha256, 'testFile', out.testFile, ...
    'resultsFile', out.resultsFile, 'config', out.config, 'testManager', out.runSummary, ...
    'metrics', out.metrics, 'checks', out.checks, 'results', out.results));
writeTable(out.results, resultsCsv, "diagnostics");
writeJson(requirementJson, struct('runId', out.runId, 'scope', char(string(out.metrics.scope)), 'requirements', out.requirements));
writeTable(out.requirements, requirementCsv, "");

failedRows = out.results(string([out.results.outcome]) ~= "Passed" & string([out.results.outcome]) ~= "NOT_SELECTED");
diag = struct('testId', {}, 'requirementId', {}, 'testLine', {}, 'outcome', {}, 'expected', {}, 'actual', {}, 'diagnostics', {});
for r = failedRows(:)'
    diag(end + 1) = struct('testId', r.testId, 'requirementId', r.requirementId, 'testLine', r.testLine, ...
        'outcome', r.outcome, 'expected', r.expected, 'actual', r.actual, 'diagnostics', {cellstr(r.diagnostics(:))'}); %#ok<AGROW>
end
writeJson(diagnosticsJson, struct('runId', out.runId, 'failedTests', diag, 'findings', out.findings));
if ~isempty(out.ref)
    writetable(out.ref.log, simLogCsv);
end

artifacts = ["artifacts/stage10/mil_test_results.json", "artifacts/stage10/mil_test_results.csv", ...
    "artifacts/stage10/requirement_verification_status.json", "artifacts/stage10/requirement_verification_status.csv", ...
    "artifacts/stage10/failed_test_diagnostics.json", "artifacts/stage10/simulation_log.csv", ...
    "artifacts/stage10/stage10_status.json", "reports/stage10_mil_report.md", ...
    string(relativePath(repoRoot, out.logFile))];
if strlength(out.resultsFile) > 0, artifacts = [string(out.resultsFile), artifacts]; end
status = struct('runId', char(out.runId), 'stage', 'MODEL_IN_THE_LOOP_TESTING', ...
    'status', char(out.status), 'errors', {cellstr(out.errors(:))'}, 'warnings', {cellstr(out.warnings(:))'}, ...
    'information', {cellstr(out.assumptions(:))'}, 'limitations', {{}}, ...
    'artifacts', {cellstr(artifacts(:))'}, 'metrics', out.metrics, 'nextStage', nextStage(failed));
writeJson(statusJson, status);

m = out.metrics;
fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 10 Model-in-the-Loop Test Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Model: `%s` (SHA-256 `%s`, unchanged by this run)\n", out.modelFile, out.modelFileSha256);
fprintf(fid, "- Test file: `%s`\n- Native results: `%s`\n", out.testFile, out.resultsFile);
if ~isempty(fieldnames(out.config))
    c = out.config;
    fprintf(fid, "- MIL configuration: simulation mode Normal (model setting `%s`), %s solver `%s`, step %s s, MATLAB %s, harness `%s`\n", ...
        c.simulationMode, c.solverType, c.solver, c.fixedStep, c.release, c.harness);
    fprintf(fid, "- Scope: **%s**\n", c.scope);
end
fprintf(fid, "- Test Manager: %s in %.0f s\n", out.runSummary.outcome, out.runSummary.duration);
fprintf(fid, "- Tests: %d total, %d selected, %d passed, %d failed, %d not selected\n", ...
    m.testsTotal, m.testsSelected, m.passed, m.failed, m.notSelected);
fprintf(fid, "- Requirements verified: %d of %d\n- Checks: %d; errors: %d; warnings: %d\n\n", ...
    m.requirementsVerified, m.requirements, m.checks, m.errors, m.warnings);
fprintf(fid, "## Requirement Verification Status\n\n| Requirement | Tests | Passed | Failed | Not run | Status |\n|---|---|---|---|---|---|\n");
for r = out.requirements(:)'
    fprintf(fid, "| %s | %d | %d | %d | %d | **%s** |\n", r.requirementId, r.tests, r.passed, r.failed, r.notRun, r.status);
end
fprintf(fid, "\n## Checks\n\n| Check | Description | Result | Errors | Warnings |\n|---|---|---|---|---|\n");
for c = out.checks(:)'
    fprintf(fid, "| `%s` | %s | %s | %d | %d |\n", c.id, c.title, upper(c.outcome), c.errors, c.warnings);
end
fprintf(fid, "\n## Test Results\n\n| Test ID | Requirement | Line | Type | Outcome | Expected | Actual | Time (s) |\n|---|---|---|---|---|---|---|---|\n");
for r = out.results(:)'
    fprintf(fid, "| %s | %s | %d | %s | %s | `%s` | `%s` | %.1f |\n", r.testId, r.requirementId, r.testLine, ...
        r.testType, r.outcome, r.expected, r.actual, r.durationSeconds);
end
fprintf(fid, "\n## Failed-Test Diagnostics\n\n");
if isempty(diag)
    fprintf(fid, "None.\n");
else
    for d = diag(:)'
        fprintf(fid, "- `%s` (line %d, %s): expected `%s`, actual `%s`. %s\n", d.testId, d.testLine, d.outcome, ...
            d.expected, d.actual, strjoin(string(d.diagnostics), " | "));
    end
end
fprintf(fid, "\n## Findings\n\n");
if isempty(out.findings)
    fprintf(fid, "None.\n");
else
    for f = out.findings(:)'
        fprintf(fid, "- **%s** `%s` %s: %s\n", upper(f.severity), f.check, f.location, f.message);
    end
end
fprintf(fid, "\n## Operating Information\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);
end

function next = nextStage(failed)
next = 'AUTOSAR_C_CODE_GENERATION';
if failed, next = ''; end
end

function writeTable(rows, path, dropField)
if isempty(rows)
    T = table();
else
    if strlength(dropField) > 0
        for k = 1:numel(rows)
            rows(k).(char(dropField)) = char(strjoin(rows(k).(char(dropField)), " | "));
        end
    end
    T = struct2table(rows, "AsArray", true);
    T = convertvars(T, @isstring, @cellstr);
end
writetable(T, path);
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end
