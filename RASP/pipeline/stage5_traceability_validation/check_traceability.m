% check_traceability.m
% RASP Stage 5 — Requirements-to-Model Traceability Validation
% Creates the Simulink Requirements links for the Stage 4 model, reads them back,
% and validates them (missing, broken, stale, orphan, re-linked, planned tests).
% Writes the traceability matrix, orphan/missing reports and status JSON.
%
% Run:
%   matlab -batch "run('pipeline/stage5_traceability_validation/check_traceability.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
addpath(stageDir);

runId = getenv("RASP_RUN_ID");
if isempty(runId)
    runId = sprintf("RUN-%s-0001", datestr(now, "yyyy"));
end
runId = string(runId);
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage5_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

errors = strings(0);
warnings = strings(0);
result = [];
syncSummary = struct('created', 0, 'refreshed', 0);
plannedTests = containers.Map('KeyType', 'char', 'ValueType', 'any');
testFileExists = false;
modelFile = "";
active = struct('RequirementID', {}, 'Title', {}, 'Description', {});

% --- Gate: Stage 4 must not have failed ---
stage4StatusPath = fullfile(repoRoot, "artifacts", "stage4", "stage4_status.json");
manifestPath = fullfile(repoRoot, "artifacts", "stage4", "model_generation_manifest.json");
if ~isfile(stage4StatusPath) || ~isfile(manifestPath)
    errors(end + 1) = "Stage 4 status or manifest is missing; run Stage 4 first.";
else
    stage4 = jsondecode(fileread(stage4StatusPath));
    if ~any(string(stage4.status) == ["PASSED", "WARNING"])
        errors(end + 1) = "Stage 4 status is " + string(stage4.status) + ".";
    end
end

if isempty(errors)
    manifest = jsondecode(fileread(manifestPath));
    modelFile = fullfile(repoRoot, manifest.modelFile);
    modelFolder = fileparts(modelFile);
    reqSetPath = fullfile(repoRoot, "requirements", "project_requirements.slreqx");
    allRequirements = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements.json")));
    active = allRequirements(arrayfun(@(r) strcmp(string(r.Status), "Active"), allRequirements));
    reqManifest = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements_manifest.json")));
    impact = jsondecode(fileread(fullfile(repoRoot, "requirements", "impact_analysis.json")));
    impactedIds = string(impact.impactedRequirementIds(:))';
    manifestCurrent = strcmp(string(manifest.requirementsSourceHash), string(reqManifest.sourceHash));

    if ~isfile(modelFile) || ~isfile(reqSetPath)
        errors(end + 1) = "Model file or requirement set is missing.";
    end
end

if isempty(errors)
    % The data dictionary and requirement set are resolved through the MATLAB path.
    addpath(modelFolder, fileparts(reqSetPath));
    pathCleanup = onCleanup(@() rmpath(modelFolder, fileparts(reqSetPath)));

    % Planned tests (the workbook is validated in depth by Stage 8).
    testFile = fullfile(repoRoot, "tests", "test_cases.xlsx");
    testFileExists = isfile(testFile);
    datasetFile = fullfile(repoRoot, "artifacts", "stage8", "normalized_test_dataset.json");
    if testFileExists && isfile(datasetFile)
        % Scenario-format workbooks are normalised by Stage 8; use that dataset.
        try
            dataset = jsondecode(fileread(datasetFile));
            for r = 1:numel(dataset.tests)
                reqId = char(string(dataset.tests(r).requirementId));
                list = {};
                if plannedTests.isKey(reqId), list = plannedTests(reqId); end
                list{end + 1} = char(string(dataset.tests(r).testId)); %#ok<SAGROW>
                plannedTests(reqId) = list;
            end
        catch err
            errors(end + 1) = "Cannot read " + string(datasetFile) + ": " + string(err.message);
        end
    elseif testFileExists
        try
            tbl = readtable(testFile, "Sheet", "TestCases", "TextType", "string", "VariableNamingRule", "preserve");
            names = lower(regexprep(string(tbl.Properties.VariableNames), "[^A-Za-z]", ""));
            reqCol = find(names == "requirementid", 1);
            testCol = find(names == "testid", 1);
            if isempty(reqCol) || isempty(testCol)
                errors(end + 1) = "tests/test_cases.xlsx: TestCases sheet needs 'Test ID' and 'Requirement ID' columns.";
            else
                for r = 1:height(tbl)
                    reqId = char(tbl{r, reqCol});
                    list = {};
                    if plannedTests.isKey(reqId), list = plannedTests(reqId); end
                    list{end + 1} = char(tbl{r, testCol}); %#ok<SAGROW>
                    plannedTests(reqId) = list;
                end
            end
        catch err
            errors(end + 1) = "Cannot read tests/test_cases.xlsx: " + string(err.message);
        end
    end
end

if isempty(errors)
    try
        logMsg("INFO", "Synchronising requirement links for " + modelFile);
        syncSummary = sync_traceability_links(modelFile, manifest.elements, reqSetPath, active, manifestCurrent);
        logMsg("INFO", sprintf("Links created: %d, refreshed: %d.", syncSummary.created, syncSummary.refreshed));
        result = validate_traceability(modelFile, manifest.elements, reqSetPath, active, ...
            impactedIds, plannedTests, testFileExists, manifestCurrent);
    catch err
        errors(end + 1) = "Traceability processing failed: " + string(err.message);
    end
end

if ~isempty(result)
    for c = result.checks
        if c.passed
            logMsg("INFO", c.name + ": " + c.detail);
        elseif strcmp(c.severity, "warning")
            logMsg("WARNING", c.name + ": " + c.detail);
            warnings(end + 1) = string(c.name) + ": " + string(c.detail); %#ok<SAGROW>
        else
            logMsg("ERROR", c.name + ": " + c.detail);
            errors(end + 1) = string(c.name) + ": " + string(c.detail); %#ok<SAGROW>
        end
    end
end

status = "PASSED";
if ~isempty(errors)
    status = "FAILED";
elseif ~isempty(warnings)
    status = "WARNING";
end

if ~isempty(result)
    ctx = struct('runId', runId, 'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"), ...
        'modelFile', modelFile, 'requirements', active, 'result', result, ...
        'plannedTests', plannedTests, 'testFileExists', testFileExists, 'syncSummary', syncSummary, ...
        'warnings', warnings, 'errors', errors, 'logFile', logFile, 'status', status);
    write_stage5_outputs(repoRoot, ctx);
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    statusDir = fullfile(repoRoot, "artifacts", "stage5");
    if ~isfolder(statusDir), mkdir(statusDir); end
    fid = fopen(fullfile(statusDir, "traceability_status.json"), "w");
    fwrite(fid, jsonencode(struct('runId', char(runId), 'stage', 'TRACEABILITY', 'status', 'FAILED', ...
        'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, 'artifacts', {{}}, ...
        'metrics', struct(), 'nextStage', ''), "PrettyPrint", true));
    fclose(fid);
end

fprintf("Stage 5 %s\n", status);
if status == "FAILED"
    fprintf(2, "%s\n", strjoin(errors, newline));
    error("RASP:Stage5Failed", "Stage 5 failed; see %s", logFile);
end
