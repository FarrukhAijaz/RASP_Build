function artifacts = write_stage12_outputs(repoRoot, out)
%WRITE_STAGE12_OUTPUTS Write the SIL results, MIL/SIL comparison, build log, diagnostics, status and reports.
%   out fields: runId, generatedAt, status, modelFile, modelFileSha256, testFile, resultsFile, config,
%   runSummary, results, requirements, ref, comparison, codeRows, tolerances, buildLog, checks, findings,
%   errors, warnings, assumptions, information, limitations, logFile, metrics.

artifactDir = fullfile(repoRoot, "artifacts", "stage12");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end

resultsJson = fullfile(artifactDir, "sil_test_results.json");
resultsCsv = fullfile(artifactDir, "sil_test_results.csv");
comparisonJson = fullfile(artifactDir, "mil_sil_comparison.json");
comparisonCsv = fullfile(artifactDir, "mil_sil_comparison.csv");
requirementJson = fullfile(artifactDir, "requirement_verification_status.json");
requirementCsv = fullfile(artifactDir, "requirement_verification_status.csv");
diagnosticsJson = fullfile(artifactDir, "failed_test_diagnostics.json");
simLogCsv = fullfile(artifactDir, "sil_simulation_log.csv");
buildLogFile = fullfile(artifactDir, "sil_build.log");
statusJson = fullfile(artifactDir, "stage12_status.json");
reportMd = fullfile(reportDir, "stage12_sil_report.md");
equivalenceMd = fullfile(reportDir, "stage12_mil_sil_equivalence_report.md");

failed = out.status == "FAILED";
writeJson(resultsJson, struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
    'modelFile', out.modelFile, 'modelFileSha256', out.modelFileSha256, 'testFile', out.testFile, ...
    'resultsFile', out.resultsFile, 'config', out.config, 'testManager', out.runSummary, ...
    'metrics', out.metrics, 'checks', out.checks, 'results', out.results));
writeTable(out.results, resultsCsv, "diagnostics");
writeJson(requirementJson, struct('runId', out.runId, 'scope', char(string(out.metrics.scope)), 'requirements', out.requirements));
writeTable(out.requirements, requirementCsv, "");
writeJson(comparisonJson, struct('runId', out.runId, 'milLog', 'artifacts/stage10/simulation_log.csv', ...
    'silLog', 'artifacts/stage12/sil_simulation_log.csv', 'tolerances', out.tolerances, ...
    'cycles', out.comparison.milCycles, 'signals', out.comparison.signals, 'problems', {cellstr(out.comparison.problems(:))'}, ...
    'codeComparison', out.codeRows));
if ~isempty(out.comparison.cycles)
    writetable(out.comparison.cycles, comparisonCsv);
end
if ~isempty(out.ref)
    writetable(out.ref.log, simLogCsv);
end
fid = fopen(buildLogFile, "w");
fwrite(fid, out.buildLog);
fclose(fid);

failedRows = out.results(string([out.results.outcome]) ~= "Passed" & string([out.results.outcome]) ~= "NOT_SELECTED");
diag = struct('testId', {}, 'requirementId', {}, 'testLine', {}, 'outcome', {}, 'expected', {}, 'actual', {}, 'diagnostics', {});
for r = failedRows(:)'
    diag(end + 1) = struct('testId', r.testId, 'requirementId', r.requirementId, 'testLine', r.testLine, ...
        'outcome', r.outcome, 'expected', r.expected, 'actual', r.actual, 'diagnostics', {cellstr(r.diagnostics(:))'}); %#ok<AGROW>
end
writeJson(diagnosticsJson, struct('runId', out.runId, 'failedTests', diag, 'findings', out.findings));

artifacts = ["artifacts/stage12/sil_test_results.json", "artifacts/stage12/sil_test_results.csv", ...
    "artifacts/stage12/mil_sil_comparison.json", "artifacts/stage12/mil_sil_comparison.csv", ...
    "artifacts/stage12/sil_simulation_log.csv", "artifacts/stage12/sil_build.log", ...
    "artifacts/stage12/requirement_verification_status.json", "artifacts/stage12/requirement_verification_status.csv", ...
    "artifacts/stage12/failed_test_diagnostics.json", "artifacts/stage12/stage12_status.json", ...
    "reports/stage12_sil_report.md", "reports/stage12_mil_sil_equivalence_report.md", ...
    string(relativePath(repoRoot, out.logFile))];
if strlength(out.resultsFile) > 0, artifacts = [string(out.resultsFile), artifacts]; end
status = struct('runId', char(out.runId), 'stage', 'SOFTWARE_IN_THE_LOOP_TESTING', ...
    'status', char(out.status), 'errors', {cellstr(out.errors(:))'}, 'warnings', {cellstr(out.warnings(:))'}, ...
    'information', {cellstr(out.information(:))'}, 'limitations', {cellstr(out.limitations(:))'}, ...
    'artifacts', {cellstr(artifacts(:))'}, 'metrics', out.metrics, 'nextStage', nextStage(failed));
writeJson(statusJson, status);

m = out.metrics;
fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 12 Software-in-the-Loop Test Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Model: `%s` (SHA-256 `%s`, unchanged by this run)\n", out.modelFile, out.modelFileSha256);
fprintf(fid, "- Test file: `%s`\n- Native results: `%s`\n- Build log: `artifacts/stage12/sil_build.log`\n", out.testFile, out.resultsFile);
if ~isempty(fieldnames(out.config))
    c = out.config;
    fprintf(fid, "- SIL configuration: Software-in-the-Loop (SIL) on every test case, %s solver `%s`, step %s s, hardware `%s` (saved in model: `%s`), MATLAB %s, harness `%s`\n", ...
        c.solverType, c.solver, c.fixedStep, c.silHardware, c.savedHardware, c.release, c.harness);
    fprintf(fid, "- Scope: **%s**\n", c.scope);
end
fprintf(fid, "- Test Manager: %s in %.0f s\n", out.runSummary.outcome, out.runSummary.duration);
fprintf(fid, "- Tests: %d total, %d selected, %d passed, %d failed, %d not selected\n", ...
    m.testsTotal, m.testsSelected, m.passed, m.failed, m.notSelected);
fprintf(fid, "- Requirements verified: %d of %d\n- MIL/SIL: %d signals compared over %d cycles, %d not equivalent\n", ...
    m.requirementsVerified, m.requirements, m.signalsCompared, m.cyclesCompared, m.signalsDifferent);
fprintf(fid, "- Checks: %d; errors: %d; warnings: %d\n\n", m.checks, m.errors, m.warnings);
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
for a = out.information(:)'
    fprintf(fid, "- %s\n", a);
end
fprintf(fid, "\n## Delivery Limitations\n\n");
for a = out.limitations(:)'
    fprintf(fid, "- %s\n", a);
end
fprintf(fid, "\n## Unresolved Assumptions\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);

fid = fopen(equivalenceMd, "w");
fprintf(fid, "# Stage 12 MIL/SIL Equivalence Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- MIL reference: `artifacts/stage10/simulation_log.csv` (%d cycles)\n", out.comparison.milCycles);
fprintf(fid, "- SIL log: `artifacts/stage12/sil_simulation_log.csv` (%d cycles)\n", out.comparison.silCycles);
fprintf(fid, "- Approved tolerance: %g absolute by default (`checks/sil/mil_sil_tolerances.json`), %d signal override(s)\n\n", ...
    out.tolerances.defaultAbsolute, numel(out.tolerances.signals));
fprintf(fid, "## Signal Comparison\n\n| Signal | Kind | Cycles | Cycles differing | Max difference | Tolerance | Result |\n|---|---|---|---|---|---|---|\n");
for s = out.comparison.signals(:)'
    fprintf(fid, "| `%s` | %s | %d | %d | %g | %g | **%s** |\n", s.name, s.kind, s.cycles, s.differingCycles, ...
        s.maxAbsDiff, s.tolerance, s.status);
end
if ~isempty(out.comparison.problems)
    fprintf(fid, "\n## Comparison Problems\n\n");
    for p = out.comparison.problems(:)'
        fprintf(fid, "- %s\n", p);
    end
end
fprintf(fid, "\n## Code Under Test Versus Stage 11 Package\n\n| File | Result | Detail |\n|---|---|---|\n");
for r = out.codeRows(:)'
    fprintf(fid, "| `%s` | **%s** | %s |\n", r.file, r.status, r.detail);
end
fprintf(fid, "\n## Differences\n\n");
diffs = out.comparison.signals(string([out.comparison.signals.status]) ~= "EQUIVALENT");
codeDiffs = out.codeRows(string([out.codeRows.status]) ~= "IDENTICAL");
if isempty(diffs) && isempty(codeDiffs) && isempty(out.comparison.problems)
    fprintf(fid, "None. MIL and SIL agree in every cycle and the tested code equals the Stage 11 code.\n");
else
    for s = diffs(:)'
        fprintf(fid, "- Signal `%s` differs in %d cycle(s) (max %g, tolerance %g).\n", s.name, s.differingCycles, s.maxAbsDiff, s.tolerance);
    end
    for r = codeDiffs(:)'
        fprintf(fid, "- File `%s` is %s: %s\n", r.file, r.status, r.detail);
    end
end
fclose(fid);
end

function next = nextStage(failed)
next = 'FINAL_REPORTING_AND_ARTIFACT_PACKAGING';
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
