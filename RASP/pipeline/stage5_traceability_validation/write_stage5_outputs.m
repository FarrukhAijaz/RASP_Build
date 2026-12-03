function artifacts = write_stage5_outputs(repoRoot, ctx)
%WRITE_STAGE5_OUTPUTS Write the traceability matrix, orphan/missing reports and status JSON.
%   ctx fields: runId, generatedAt, modelFile, requirements, elements, result,
%   plannedTests, testFileExists, syncSummary, warnings, errors, logFile, status.

artifactDir = fullfile(repoRoot, "artifacts", "stage5");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end

matrixJson = fullfile(artifactDir, "traceability_matrix.json");
statusJson = fullfile(artifactDir, "traceability_status.json");
matrixMd = fullfile(reportDir, "stage5_traceability_matrix.md");
orphanMd = fullfile(reportDir, "stage5_orphan_link_report.md");
missingMd = fullfile(reportDir, "stage5_missing_link_report.md");

result = ctx.result;
status = ctx.status;

% --- matrix rows: one per requirement ---
reqRows = struct('requirementId', {}, 'title', {}, 'links', {}, 'tests', {}, 'testResult', {});
for i = 1:numel(ctx.requirements)
    id = string(ctx.requirements(i).RequirementID);
    mine = result.links(string({result.links.requirementId}) == id);
    targets = struct('sid', {}, 'path', {}, 'resolved', {});
    for j = 1:numel(mine)
        targets(end + 1) = struct('sid', mine(j).sourceSid, 'path', mine(j).sourcePath, ...
            'resolved', mine(j).resolved); %#ok<AGROW>
    end
    tests = {};
    if ctx.plannedTests.isKey(char(id))
        tests = ctx.plannedTests(char(id));
    end
    reqRows(end + 1) = struct('requirementId', char(id), 'title', char(string(ctx.requirements(i).Title)), ...
        'links', targets, 'tests', {tests}, 'testResult', 'pending (Stage 10)'); %#ok<AGROW>
end
matrix = struct('runId', ctx.runId, 'generatedAt', ctx.generatedAt, ...
    'model', relativePath(repoRoot, ctx.modelFile), 'chain', ...
    'Source requirement -> Simulink Requirement object -> Model element -> Test case -> Test result', ...
    'requirements', reqRows);
writeJson(matrixJson, matrix);

% --- matrix report ---
fid = fopen(matrixMd, "w");
fprintf(fid, "# Stage 5 Requirements-to-Model Traceability Matrix\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Model: `%s`\n", ctx.runId, ctx.generatedAt, relativePath(repoRoot, ctx.modelFile));
fprintf(fid, "- Links created this run: %d, refreshed: %d, total links: %d\n\n", ...
    ctx.syncSummary.created, ctx.syncSummary.refreshed, numel(result.links));
fprintf(fid, "## Requirement Summary\n\n| Requirement | Linked elements | Planned tests | Test result |\n|---|---|---|---|\n");
for i = 1:numel(reqRows)
    testText = "none planned";
    if ~isempty(reqRows(i).tests), testText = strjoin(string(reqRows(i).tests), ", "); end
    fprintf(fid, "| %s | %d | %s | %s |\n", reqRows(i).requirementId, numel(reqRows(i).links), testText, reqRows(i).testResult);
end
fprintf(fid, "\n## Requirement to Model Element Matrix\n\n| Requirement | Link type | Model element | Resolved |\n|---|---|---|---|\n");
for i = 1:numel(result.links)
    l = result.links(i);
    fprintf(fid, "| %s | %s | `%s` | %s |\n", l.requirementId, l.type, strrep(l.sourcePath, "|", "\|"), yesNo(l.resolved));
end
fprintf(fid, "\n## Checks\n\n| Check | Severity | Result | Detail |\n|---|---|---|---|\n");
for i = 1:numel(result.checks)
    c = result.checks(i);
    fprintf(fid, "| %s | %s | %s | %s |\n", c.name, c.severity, passText(c.passed), c.detail);
end
fprintf(fid, "\n## Overall Status: %s\n", status);
fclose(fid);

% --- orphan report ---
fid = fopen(orphanMd, "w");
fprintf(fid, "# Stage 5 Orphan, Broken and Stale Link Report\n\n- Run: %s\n\n", ctx.runId);
writeLinkTable(fid, "Orphan links (no matching Stage 4 manifest mapping)", result.orphans);
writeLinkTable(fid, "Broken links (source or destination does not resolve)", result.broken);
writeLinkTable(fid, "Stale links (made against older requirement text)", result.stale);
fclose(fid);

% --- missing report ---
fid = fopen(missingMd, "w");
fprintf(fid, "# Stage 5 Missing Link Report\n\n- Run: %s\n\n", ctx.runId);
fprintf(fid, "## Link-required model elements without a link\n\n");
if isempty(result.missing)
    fprintf(fid, "None.\n\n");
else
    fprintf(fid, "| Requirement | Kind | Model element |\n|---|---|---|\n");
    for i = 1:numel(result.missing)
        m = result.missing(i);
        fprintf(fid, "| %s | %s | `%s` |\n", m.requirementId, m.kind, strrep(m.sourcePath, "|", "\|"));
    end
    fprintf(fid, "\n");
end
fprintf(fid, "## Requirements without any model link\n\n");
printList(fid, result.unlinkedRequirements);
fprintf(fid, "## Requirements without a planned test\n\n");
if ~ctx.testFileExists
    fprintf(fid, "`tests/test_cases.xlsx` is not available yet, so no test is planned for any requirement. This is a warning until Stage 8 receives the workbook.\n\n");
end
printList(fid, result.untestedRequirements);
fclose(fid);

% --- status contract ---
reqsLinked = numel(ctx.requirements) - numel(result.unlinkedRequirements);
metrics = struct('requirements', numel(ctx.requirements), 'traced', reqsLinked, ...
    'untraced', numel(result.unlinkedRequirements), 'links', numel(result.links), ...
    'missingLinks', numel(result.missing), 'orphanLinks', numel(result.orphans), ...
    'brokenLinks', numel(result.broken), 'staleLinks', numel(result.stale), ...
    'requirementsWithoutPlannedTest', numel(result.untestedRequirements));
nextStage = "AUTOSAR_CONFIGURATION";
if status == "FAILED", nextStage = ""; end
artifacts = {relativePath(repoRoot, matrixJson), relativePath(repoRoot, statusJson), ...
    relativePath(repoRoot, matrixMd), relativePath(repoRoot, orphanMd), relativePath(repoRoot, missingMd), ...
    relativePath(repoRoot, ctx.logFile)};
writeJson(statusJson, struct('runId', ctx.runId, 'stage', 'TRACEABILITY', 'status', char(status), ...
    'errors', {cellstr(ctx.errors(:))'}, 'warnings', {cellstr(ctx.warnings(:))'}, ...
    'artifacts', {artifacts}, 'metrics', metrics, 'nextStage', char(nextStage)));
end

function writeLinkTable(fid, titleText, links)
fprintf(fid, "## %s\n\n", titleText);
if isempty(links)
    fprintf(fid, "None.\n\n");
    return
end
fprintf(fid, "| Requirement | Model element | SID |\n|---|---|---|\n");
for i = 1:numel(links)
    fprintf(fid, "| %s | `%s` | %s |\n", links(i).requirementId, strrep(links(i).sourcePath, "|", "\|"), links(i).sourceSid);
end
fprintf(fid, "\n");
end

function printList(fid, list)
if isempty(list)
    fprintf(fid, "None.\n\n");
else
    for item = string(list(:))'
        fprintf(fid, "- %s\n", item);
    end
    fprintf(fid, "\n");
end
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end

function t = yesNo(flag)
if flag, t = "yes"; else, t = "no"; end
end

function t = passText(flag)
if flag, t = "PASS"; else, t = "FAIL"; end
end
