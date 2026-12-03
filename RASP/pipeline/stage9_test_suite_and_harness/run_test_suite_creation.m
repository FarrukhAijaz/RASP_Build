% run_test_suite_creation.m
% RASP Stage 9 — Simulink Test Suite and Harness Creation
% Builds the Test Manager objects from the Stage 8 normalized dataset: scenario input MAT files, the
% external model harness, the test file (one suite per requirement, one test case per test ID, custom
% assessment, requirement links), then reloads the saved file and verifies it. Tests are not executed.
% The model itself is only read; its file hash is verified before and after.
%
% Run:
%   matlab -batch "run('pipeline/stage9_test_suite_and_harness/run_test_suite_creation.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
helperDirs = [string(stageDir), fullfile(repoRoot, "pipeline", "stage6_autosar_configuration"), ...
    fullfile(repoRoot, "pipeline", "stage8_test_input_validation")];

originalHelperPath = path;
helperPathCleanup = onCleanup(@() path(originalHelperPath));
addpath(char(strjoin(helperDirs, pathsep)));

runId = getenv("RASP_RUN_ID");
if isempty(runId)
    runId = sprintf("RUN-%s-0001", datestr(now, "yyyy"));
end
runId = string(runId);
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage9_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

harnessName = "DtcHarness";
testFileRel = "tests/test_manager/iacc_dtc_manager_tests.mldatx";
harnessDirRel = "model/harnesses";
dataDirRel = "tests/test_data";

errors = strings(0);
warnings = strings(0);
checks = struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {});
findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
rows = struct('testId', {}, 'requirementId', {}, 'suite', {}, 'stopTime', {}, 'harness', {}, ...
    'inputStatus', {}, 'assessmentEnabled', {}, 'linkedRequirement', {}, 'enabled', {});
inputFiles = struct('file', {}, 'scenario', {}, 'cycles', {});
suites = struct('name', {}, 'testCases', {});
harness = struct('name', char(harnessName), 'owner', '', 'file', '', 'registry', '');
modelRel = "";
modelHash = "";

% --- Gate: Stage 8 must have passed and the workbook must be the validated one ---
path8 = fullfile(repoRoot, "artifacts", "stage8", "stage8_status.json");
datasetFile = fullfile(repoRoot, "artifacts", "stage8", "normalized_test_dataset.json");
workbookFile = fullfile(repoRoot, "tests", "test_cases.xlsx");
if isfile(path8)
    stage8 = string(jsondecode(fileread(path8)).status);
else
    stage8 = "MISSING";
end
if ~any(stage8 == ["PASSED", "WARNING"])
    errors(end + 1) = "STAGE8 status is " + stage8 + "; Stage 9 needs Stage 8 to have passed.";
elseif ~isfile(datasetFile)
    errors(end + 1) = "The Stage 8 normalized dataset is missing.";
end

if isempty(errors)
    try
        dataset = jsondecode(fileread(datasetFile));
        tests = dataset.tests;
        s6 = jsondecode(fileread(fullfile(repoRoot, "artifacts", "stage6", "autosar_configuration_manifest.json")));
        modelFile = fullfile(repoRoot, char(s6.modelFile));
        modelRel = string(s6.modelFile);
        [modelFolder, modelName] = fileparts(modelFile);
        modelName = string(modelName);
        modelHash = string(file_sha256(modelFile));
        if string(file_sha256(workbookFile)) ~= string(dataset.workbookSha256)
            errors(end + 1) = "tests/test_cases.xlsx changed after Stage 8; re-run Stage 8 first.";
        end
        reqSetPath = fullfile(repoRoot, "requirements", "project_requirements.slreqx");
        if ~isfile(reqSetPath)
            errors(end + 1) = "requirements/project_requirements.slreqx is missing.";
        end
    catch err
        errors(end + 1) = "Cannot read Stage 9 inputs: " + string(err.message);
    end
end

% --- Build and verify ---
if isempty(errors)
    try
        listing = dir(modelFolder);
        listing = listing(~[listing.isdir] & ~endsWith({listing.name}, "_harnessInfo.xml"));
        companions = string(fullfile({listing.folder}, {listing.name}));
        before = arrayfun(@(f) string(file_sha256(f)), companions);

        bdclose("all");
        sltest.testmanager.close;
        spec = jsondecode(fileread(fullfile(repoRoot, "autosar", "mappings", "autosar_spec.json")));
        ports = read_model_ports(modelFile, repoRoot, spec);
        % The externally saved harness file must be on the MATLAB path for load and input mapping.
        projectPaths = {char(modelFolder), char(fullfile(repoRoot, "requirements")), char(fullfile(repoRoot, harnessDirRel))};
        addpath(projectPaths{:});
        modelPathCleanup = onCleanup(@() rmpath(projectPaths{:}));
        inports = ports([ports.direction] == "Inport");
        [~, order] = sort([inports.port]);
        inputOrder = [inports(order).name];
        baseSampleTime = dataset.baseSampleTimeSeconds;
        logMsg("INFO", "Input port order: " + strjoin(inputOrder, ", "));

        % 1. Scenario input data
        if ~isfolder(fullfile(repoRoot, dataDirRel)), mkdir(fullfile(repoRoot, dataDirRel)); end
        scenarioNames = unique(string({tests.scenario}), "stable");
        scenarios = struct('name', {}, 'inputFile', {}, 'inputRelative', {}, 'endCycle', {}, 'stopTime', {}, 'testIds', {});
        for sn = scenarioNames
            sel = tests(string({tests.scenario}) == sn);
            matName = sn + "_inputs.mat";
            info = build_input_dataset(sel, inputOrder, baseSampleTime, fullfile(repoRoot, dataDirRel, matName));
            scenarios(end + 1) = struct('name', sn, 'inputFile', string(info.file), 'inputRelative', matName, ...
                'endCycle', info.endCycle, 'stopTime', info.stopTime, 'testIds', {string({sel.testId})}); %#ok<SAGROW>
            inputFiles(end + 1) = struct('file', dataDirRel + "/" + matName, 'scenario', sn, 'cycles', info.cycles); %#ok<SAGROW>
            logMsg("INFO", sprintf("Input data %s: %d cycles, %d test lines.", matName, info.cycles, numel(sel)));
        end

        % 2. Harness
        h = create_model_harness(modelFile, harnessName, fullfile(repoRoot, harnessDirRel));
        harness = struct('name', char(h.name), 'owner', char(h.owner), ...
            'file', char(harnessDirRel + "/" + harnessName + ".slx"), ...
            'registry', char(strrep(h.registry, string(repoRoot) + filesep, "")));
        logMsg("INFO", "Harness created: " + h.file);
        bdclose("all");
        load_system(modelFile);

        % 3. Test file
        ctx = struct('testFile', string(fullfile(repoRoot, testFileRel)), 'modelName', modelName, ...
            'harnessName', harnessName, 'requirementSetPath', string(reqSetPath), 'tests', tests, ...
            'scenarios', scenarios, 'baseSampleTime', baseSampleTime);
        if ~isfolder(fileparts(ctx.testFile)), mkdir(fileparts(ctx.testFile)); end
        build_test_file(ctx);
        logMsg("INFO", "Test file saved: " + testFileRel);

        % 4. Reload and verify
        sltest.testmanager.close;
        [checks, findings, rows] = verify_test_file(ctx);
        for f = findings(:)'
            logMsg(upper(f.severity), sprintf("%s %s: %s", f.check, f.location, f.message));
            if f.severity == "error"
                errors(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            else
                warnings(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            end
        end
        bdclose("all");
        after = arrayfun(@(f) string(file_sha256(f)), companions);
        if ~isequal(before, after)
            errors(end + 1) = "A model file (slx, slmx or sldd) changed during Stage 9; the model must stay read-only.";
        end
        suiteNames = unique(string({rows.suite}), "stable");
        for sName = suiteNames
            suites(end + 1) = struct('name', sName, 'testCases', sum(string({rows.suite}) == sName)); %#ok<SAGROW>
        end
    catch err
        errors(end + 1) = "Stage 9 execution failed: " + string(err.message);
        logMsg("ERROR", string(getReport(err, "basic", "hyperlinks", "off")));
    end
end

assumptions = [ ...
    "Each dataset test ID becomes one simulation test case on the shared harness. A case replays the scenario timeline from the model's initial state up to the end of its own line (StopTime), so state persists as in the workbook and every case is independent.";
    "Inputs are taken from MAT files generated from the Stage 8 normalized dataset (tests/test_data/<scenario>_inputs.mat, one uint8 sample per base-rate cycle, mapped by port order) because Test Manager cannot read the Script.md-style Scenario sheet signal names directly.";
    "Expected outputs are asserted by a custom criteria callback on the last sample of the line (tolerance 0, exact), and the last sample time is checked to catch an early stop. Baseline criteria are not used because they are valid only for baseline tests.";
    "No test iterations are created; the workbook defines no parameter sweeps.";
    "Creating the external harness adds iacc_dtc_manager_harnessInfo.xml next to the model; the model, its .slmx and .sldd stay byte-identical.";
    "Requirement links are stored in tests/test_manager/iacc_dtc_manager_tests~mldatx.slmx. Tests are created here and executed in Stage 10."];

findingWarnings = numel(warnings);
status = diagnostic_status(errors, warnings);
logMsg("INFO", "Stage 9 status: " + status);

if ~isempty(checks)
    linkCount = sum(arrayfun(@(r) strlength(r.linkedRequirement) > 0, rows));
    metrics = struct('suites', numel(suites), 'testCases', numel(rows), 'requirementLinks', linkCount, ...
        'requirementsCovered', numel(unique(string({rows.requirementId}))), 'checks', numel(checks), ...
        'errors', numel(errors), 'warnings', findingWarnings);
    out = struct('runId', runId, 'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"), 'status', status, ...
        'modelFile', modelRel, 'modelFileSha256', modelHash, 'testFile', testFileRel, 'harness', harness, ...
        'inputFiles', inputFiles, 'suites', suites, 'rows', rows, 'checks', checks, 'findings', findings, ...
        'warnings', warnings, 'errors', errors, 'assumptions', assumptions, 'logFile', logFile, 'metrics', metrics);
    write_stage9_outputs(repoRoot, out);
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    statusDir = fullfile(repoRoot, "artifacts", "stage9");
    if ~isfolder(statusDir), mkdir(statusDir); end
    fid = fopen(fullfile(statusDir, "stage9_status.json"), "w");
    fwrite(fid, jsonencode(struct('runId', char(runId), 'stage', 'SIMULINK_TEST_SUITE_AND_HARNESS_CREATION', ...
        'status', 'FAILED', 'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, ...
        'artifacts', {{}}, 'metrics', struct(), 'nextStage', ''), "PrettyPrint", true));
    fclose(fid);
end

fprintf("Stage 9 %s\n", status);
if status == "FAILED"
    fprintf(2, "%s\n", strjoin(errors, newline));
    error("RASP:Stage9Failed", "Stage 9 failed; see %s", logFile);
end
