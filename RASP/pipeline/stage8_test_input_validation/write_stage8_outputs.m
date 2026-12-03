function artifacts = write_stage8_outputs(repoRoot, out)
%WRITE_STAGE8_OUTPUTS Write the Stage 8 validation report, normalized dataset, mapping and status.
%   out fields: runId, generatedAt, status, workbook, workbookSha256, modelFile, modelFileSha256,
%   result (from validate_test_workbook), warnings, errors, assumptions, logFile, stageStatus, baseSampleTime.

artifactDir = fullfile(repoRoot, "artifacts", "stage8");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end
result = out.result;

reportJson = fullfile(artifactDir, "test_validation_report.json");
datasetJson = fullfile(artifactDir, "normalized_test_dataset.json");
datasetCsv = fullfile(artifactDir, "normalized_test_dataset.csv");
mappingJson = fullfile(artifactDir, "test_requirement_mapping.json");
mappingCsv = fullfile(artifactDir, "test_requirement_mapping.csv");
statusJson = fullfile(artifactDir, "stage8_status.json");
reportMd = fullfile(reportDir, "stage8_test_input_validation_report.md");

writeJson(reportJson, struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
    'workbook', out.workbook, 'workbookSha256', out.workbookSha256, 'metrics', result.metrics, ...
    'scenarios', result.scenarios, 'checks', result.checks, 'findings', result.findings));
failed = out.status == "FAILED";
datasetFiles = {datasetJson, datasetCsv, mappingJson, mappingCsv};
if failed
    % An invalid workbook must not leave a usable-looking dataset behind.
    for f = datasetFiles
        if isfile(f{1}), delete(f{1}); end
    end
else
writeJson(datasetJson, struct('runId', out.runId, 'workbook', out.workbook, 'workbookSha256', out.workbookSha256, ...
    'baseSampleTimeSeconds', out.baseSampleTime, 'toleranceNote', "Exact comparison; all signals are integer or boolean.", ...
    'tests', result.dataset));
writeJson(mappingJson, struct('runId', out.runId, 'workbookSha256', out.workbookSha256, 'mapping', result.mapping));
writeDatasetCsv(datasetCsv, result.dataset);
writeMappingCsv(mappingCsv, result.mapping);
end

datasetArtifacts = ["artifacts/stage8/normalized_test_dataset.json", "artifacts/stage8/normalized_test_dataset.csv", ...
    "artifacts/stage8/test_requirement_mapping.json", "artifacts/stage8/test_requirement_mapping.csv"];
if failed, datasetArtifacts = strings(0); end
artifacts = ["artifacts/stage8/test_validation_report.json", datasetArtifacts, "artifacts/stage8/stage8_status.json", ...
    "reports/stage8_test_input_validation_report.md", string(relativePath(repoRoot, out.logFile))];
status = struct('runId', char(out.runId), 'stage', 'TEST_INPUT_VALIDATION', 'status', char(out.status), ...
    'errors', {cellstr(out.errors(:))'}, 'warnings', {cellstr(out.warnings(:))'}, ...
    'information', {cellstr(out.assumptions(:))'}, 'limitations', {{}}, ...
    'artifacts', {cellstr(artifacts(:))'}, 'metrics', result.metrics, ...
    'nextStage', nextStage(out.status));
writeJson(statusJson, status);

fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 8 Test Input Validation Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Workbook: `%s` (SHA-256 `%s`)\n", out.workbook, out.workbookSha256);
fprintf(fid, "- Model: `%s` (SHA-256 `%s`, unchanged by this run)\n", out.modelFile, out.modelFileSha256);
m = result.metrics;
fprintf(fid, "- Sheets: %d, test lines: %d, total cycles: %d (%.2f s at %.3f s per cycle)\n", ...
    m.sheets, m.testLines, m.totalCycles, m.totalDurationSeconds, out.baseSampleTime);
fprintf(fid, "- Requirements covered: %d; checks: %d; errors: %d; warnings: %d\n\n", m.requirementsCovered, m.checks, m.errors, m.warnings);
fprintf(fid, "## Checks\n\n| Check | Description | Result | Errors | Warnings |\n|---|---|---|---|---|\n");
for c = result.checks(:)'
    fprintf(fid, "| `%s` | %s | %s | %d | %d |\n", c.id, c.title, upper(c.outcome), c.errors, c.warnings);
end
fprintf(fid, "\n## Findings\n\n");
if isempty(result.findings)
    fprintf(fid, "None.\n");
else
    for f = result.findings(:)'
        fprintf(fid, "- **%s** `%s` at `%s`: %s\n", upper(f.severity), f.check, f.location, f.message);
    end
end
if failed
    fprintf(fid, "\n## Test-to-Requirement Mapping\n\nNot written: the workbook failed validation, so no normalized dataset or mapping was produced.\n");
else
fprintf(fid, "\n## Test-to-Requirement Mapping\n\n| Requirement | Tests | Types | Test IDs |\n|---|---|---|---|\n");
for q = result.mapping(:)'
    fprintf(fid, "| %s | %d | %s | %s |\n", q.requirementId, q.testCount, strjoin(q.testTypes, ", "), strjoin(q.testIds, ", "));
end
fprintf(fid, "\n## Scenarios\n\n| Scenario | Lines | Cycles | Duration (s) | Inputs | Expected outputs |\n|---|---|---|---|---|---|\n");
for s = result.scenarios(:)'
    fprintf(fid, "| %s | %d | %d | %.2f | %s | %s |\n", s.name, s.lines, s.cycles, s.durationSeconds, ...
        strjoin(s.inputs, ", "), strjoin(s.outputs, ", "));
end
end
fprintf(fid, "\n## Operating Information\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);
end

function next = nextStage(status)
next = 'SIMULINK_TEST_SUITE_AND_HARNESS_CREATION';
if status == "FAILED", next = ''; end
end

function writeDatasetCsv(path, dataset)
if isempty(dataset)
    fid = fopen(path, "w"); fclose(fid); return
end
inNames = string(fieldnames(dataset(1).inputs))';
outNames = string(fieldnames(dataset(1).expectedOutputs))';
T = table(string({dataset.testId})', string({dataset.requirementId})', string({dataset.scenario})', ...
    [dataset.testLine]', string({dataset.testType})', string({dataset.description})', [dataset.repeatCycles]', ...
    [dataset.durationSeconds]', [dataset.startTimeSeconds]', 'VariableNames', ...
    {'testId', 'requirementId', 'scenario', 'testLine', 'testType', 'description', 'repeatCycles', 'durationSeconds', 'startTimeSeconds'});
for n = inNames
    T.(n) = arrayfun(@(d) double(d.inputs.(n)), dataset)';
end
for n = outNames
    T.("expected_" + n) = arrayfun(@(d) double(d.expectedOutputs.(n)), dataset)';
end
T.tolerance = [dataset.tolerance]';
writetable(T, path);
end

function writeMappingCsv(path, mapping)
T = table(string({mapping.requirementId})', [mapping.testCount]', ...
    arrayfun(@(q) strjoin(q.testTypes, ";"), mapping)', arrayfun(@(q) strjoin(q.testIds, ";"), mapping)', ...
    'VariableNames', {'requirementId', 'testCount', 'testTypes', 'testIds'});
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
