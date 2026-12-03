function artifacts = write_stage7_outputs(repoRoot, out)
%WRITE_STAGE7_OUTPUTS Write the Stage 7 result files, report and status JSON.
%   out fields: runId, generatedAt, status, catalog, results, warnings, errors,
%   assumptions, modelFile, modelFileSha256, logFile, stageStatus.

artifactDir = fullfile(repoRoot, "artifacts", "stage7");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end
resultsJson = fullfile(artifactDir, "model_advisor_results.json");
warningsJson = fullfile(artifactDir, "warnings.json");
failedJson = fullfile(artifactDir, "failed_checks.json");
fixLogJson = fullfile(artifactDir, "auto_correction_log.json");
statusJson = fullfile(artifactDir, "stage7_status.json");
reportMd = fullfile(reportDir, "stage7_model_advisor_report.md");
htmlReport = fullfile(reportDir, "stage7_model_advisor", "stage7_model_advisor_report.html");

results = out.results;
outcomes = [results.outcome];

writeJson(resultsJson, struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
    'modelFile', out.modelFile, 'modelFileSha256', out.modelFileSha256, 'catalogVersion', out.catalog.version, ...
    'parameters', out.catalog.parameters, 'results', results));

warningRows = struct('check', {}, 'group', {}, 'message', {}, 'recommendation', {});
failedRows = warningRows;
fixRows = struct('check', {}, 'finding', {}, 'recommendation', {}, 'applied', {}, 'reason', {});
for r = results(:)'
    for f = r.findings(:)'
        if f.status == "pass" || f.status == "info", continue; end
        row = struct('check', r.id, 'group', r.group, 'message', f.message, 'recommendation', f.recommendation);
        if f.status == "fail" && r.severity == "mandatory"
            failedRows(end + 1) = row; %#ok<AGROW>
        else
            warningRows(end + 1) = row; %#ok<AGROW>
        end
        fixRows(end + 1) = struct('check', r.id, 'finding', f.message, 'recommendation', f.recommendation, ...
            'applied', false, 'reason', "No approved fix rule; the recommendation is reported only."); %#ok<AGROW>
    end
end
writeJson(warningsJson, struct('runId', out.runId, 'warnings', warningRows));
writeJson(failedJson, struct('runId', out.runId, 'failedChecks', failedRows));
writeJson(fixLogJson, struct('runId', out.runId, 'approvedFixesApplied', 0, 'entries', fixRows));

htmlRel = relativePath(repoRoot, htmlReport);
artifacts = [ ...
    "artifacts/stage7/model_advisor_results.json", "artifacts/stage7/warnings.json", ...
    "artifacts/stage7/failed_checks.json", "artifacts/stage7/auto_correction_log.json", ...
    "artifacts/stage7/stage7_status.json", "reports/stage7_model_advisor_report.md", ...
    string(htmlRel), string(relativePath(repoRoot, out.logFile))];

metrics = struct('checks', numel(results), 'passed', sum(outcomes == "pass"), ...
    'warningChecks', sum(outcomes == "warning"), 'failedChecks', sum(outcomes == "fail"), ...
    'groups', numel(unique([results.group])), 'automaticFixesApplied', 0);
status = struct('runId', char(out.runId), 'stage', 'MODEL_ADVISOR_CHECKS', 'status', char(out.status), ...
    'errors', {cellstr(out.errors(:))'}, 'warnings', {cellstr(out.warnings(:))'}, ...
    'information', {cellstr(out.assumptions(:))'}, 'limitations', {{}}, ...
    'artifacts', {cellstr(artifacts(:))'}, 'metrics', metrics, 'nextStage', nextStage(out.status));
writeJson(statusJson, status);

fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 7 Model Advisor Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Model: `%s` (SHA-256 `%s`, unchanged by this run)\n", out.modelFile, out.modelFileSha256);
fprintf(fid, "- Catalog version: %s, %d checks in %d groups\n", out.catalog.version, numel(results), metrics.groups);
fprintf(fid, "- Model Advisor HTML report: `%s`\n", htmlRel);
fprintf(fid, "- Automatic fixes applied: 0 (none approved)\n\n");
fprintf(fid, "## Summary by Group\n\n| Group | Policy | Passed | Warning | Failed |\n|---|---|---|---|---|\n");
for g = unique([results.group], "stable")
    inGroup = results([results.group] == g);
    fprintf(fid, "| %s | %s | %d | %d | %d |\n", g, inGroup(1).severity, ...
        sum([inGroup.outcome] == "pass"), sum([inGroup.outcome] == "warning"), sum([inGroup.outcome] == "fail"));
end
fprintf(fid, "\n## Checks\n\n| Check | Group | Policy | Result | Model Advisor | Detail |\n|---|---|---|---|---|---|\n");
for r = results(:)'
    detail = strjoin(arrayfun(@(f) upper(f.status) + ": " + f.message, r.findings(:)', "UniformOutput", true), "<br>");
    fprintf(fid, "| `%s` | %s | %s | %s | %s | %s |\n", r.id, r.group, r.severity, upper(r.outcome), r.maStatus, ...
        strrep(char(detail), "|", "\|"));
end
fprintf(fid, "\n## Failed Mandatory Checks\n\n");
if isempty(failedRows)
    fprintf(fid, "None.\n");
else
    for r = failedRows(:)'
        fprintf(fid, "- `%s`: %s Recommended: %s\n", r.check, r.message, r.recommendation);
    end
end
fprintf(fid, "\n## Warnings\n\n");
if isempty(warningRows)
    fprintf(fid, "None.\n");
else
    for r = warningRows(:)'
        fprintf(fid, "- `%s`: %s Recommended: %s\n", r.check, r.message, r.recommendation);
    end
end
fprintf(fid, "\n## Auto-Correction Log\n\nNo automatic fix was applied. Recommendations above are not applied; see `artifacts/stage7/auto_correction_log.json`.\n");
fprintf(fid, "\n## Operating Information\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);
end

function next = nextStage(status)
next = 'TEST_INPUT_VALIDATION';
if status == "FAILED", next = ''; end
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end
