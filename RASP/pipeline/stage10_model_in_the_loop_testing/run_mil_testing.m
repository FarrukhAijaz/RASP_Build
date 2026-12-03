% run_mil_testing.m
% RASP Stage 10 — Model-in-the-Loop Testing
% Executes the Stage 9 Test Manager file against the model in Normal (MIL) mode, captures the results and
% simulation logs, compares actual and expected outputs with an independent single-pass simulation,
% links the results to the requirements and writes the MIL report. The model and test file are not changed.
%
% Run:
%   matlab -batch "run('pipeline/stage10_model_in_the_loop_testing/run_mil_testing.m')"
% Optional environment variables:
%   RASP_RUN_ID     override the default run id (RUN-<yyyy>-0001)
%   RASP_MIL_SCOPE  ALL (default; complete regression suite, required for release builds) or AFFECTED
%                   (only tests of requirements listed as added, modified or impacted in
%                   requirements/impact_analysis.json; all other tests are reported as NOT_SELECTED)

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
helperDirs = [string(stageDir), fullfile(repoRoot, "pipeline", "stage6_autosar_configuration")];

originalHelperPath = path;
helperPathCleanup = onCleanup(@() path(originalHelperPath));
addpath(char(strjoin(helperDirs, pathsep)));

runId = getenv("RASP_RUN_ID");
if isempty(runId)
    runId = sprintf("RUN-%s-0001", datestr(now, "yyyy"));
end
runId = string(runId);
scope = upper(string(getenv("RASP_MIL_SCOPE")));
if scope == "", scope = "ALL"; end
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage10_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

testFileRel = "tests/test_manager/iacc_dtc_manager_tests.mldatx";
resultsRel = "tests/test_results/mil_results.mldatx";
harnessName = "DtcHarness";

errors = strings(0);
warnings = strings(0);
checks = struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {});
findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
results = struct('testId', {}, 'requirementId', {}, 'suite', {}, 'testLine', {}, 'testType', {}, ...
    'selected', {}, 'outcome', {}, 'expected', {}, 'actual', {}, 'referenceMatch', {}, ...
    'durationSeconds', {}, 'linkedRequirement', {}, 'diagnostics', {});
requirements = struct('requirementId', {}, 'tests', {}, 'passed', {}, 'failed', {}, 'notRun', {}, 'status', {});
config = struct();
modelRel = "";
modelHash = "";
resultsFileRel = "";
ref = [];
runSummary = struct('outcome', "NOT_RUN", 'duration', 0);

if ~any(scope == ["ALL", "AFFECTED"])
    errors(end + 1) = "RASP_MIL_SCOPE must be ALL or AFFECTED, got " + scope + ".";
end

% --- Gate: Stage 9 must have passed, with the model and test artifacts it describes ---
path9 = fullfile(repoRoot, "artifacts", "stage9", "stage9_status.json");
manifest9Path = fullfile(repoRoot, "artifacts", "stage9", "test_suite_manifest.json");
datasetFile = fullfile(repoRoot, "artifacts", "stage8", "normalized_test_dataset.json");
if isfile(path9)
    stage9 = string(jsondecode(fileread(path9)).status);
else
    stage9 = "MISSING";
end
if ~any(stage9 == ["PASSED", "WARNING"])
    errors(end + 1) = "STAGE9 status is " + stage9 + "; Stage 10 needs Stage 9 to have passed.";
elseif ~isfile(manifest9Path) || ~isfile(datasetFile)
    errors(end + 1) = "The Stage 9 manifest or the Stage 8 normalized dataset is missing.";
end

if isempty(errors)
    try
        manifest9 = jsondecode(fileread(manifest9Path));
        dataset = jsondecode(fileread(datasetFile));
        tests = dataset.tests;
        modelRel = string(manifest9.modelFile);
        modelFile = fullfile(repoRoot, char(modelRel));
        [modelFolder, modelName] = fileparts(modelFile);
        modelName = string(modelName);
        testFile = fullfile(repoRoot, char(testFileRel));
        harnessFile = fullfile(repoRoot, char(manifest9.harness.file));
        inputMat = fullfile(repoRoot, char(manifest9.inputFiles(1).file));
        if ~isfile(modelFile) || ~isfile(testFile) || ~isfile(harnessFile) || ~isfile(inputMat)
            errors(end + 1) = "The model, test file, harness or input MAT file listed by Stage 9 is missing.";
        end
        modelHash = string(file_sha256(modelFile));
        if modelHash ~= string(manifest9.modelFileSha256)
            errors(end + 1) = "The model changed after Stage 9 (hash differs); re-run Stage 9 first.";
        end
        if numel(manifest9.inputFiles) ~= 1
            errors(end + 1) = "Stage 10 supports one scenario input file; Stage 9 lists " + numel(manifest9.inputFiles) + ".";
        end
    catch err
        errors(end + 1) = "Cannot read Stage 10 inputs: " + string(err.message);
    end
end

% --- Test selection (full regression or affected requirements) ---
if isempty(errors)
    allIds = string({tests.testId});
    if scope == "ALL"
        selectedIds = allIds;
        scopeNote = "Complete regression suite.";
    else
        impact = jsondecode(fileread(fullfile(repoRoot, "requirements", "impact_analysis.json")));
        affected = unique([string(impact.impactedRequirementIds(:))', string(impact.addedIds(:))', string(impact.modifiedIds(:))']);
        selectedIds = allIds(ismember(string({tests.requirementId}), affected));
        scopeNote = "Affected requirements: " + strjoin(affected, ", ") + ".";
        if isempty(selectedIds)
            warnings(end + 1) = "RASP_MIL_SCOPE=AFFECTED selects no tests (no requirement is added, modified or impacted); " + ...
                "run with RASP_MIL_SCOPE=ALL for release builds.";
        end
    end
    logMsg("INFO", sprintf("Scope %s: %d of %d tests selected. %s", scope, numel(selectedIds), numel(allIds), scopeNote));
end

% --- Execute ---
if isempty(errors)
    try
        testHashBefore = string(file_sha256(testFile));
        matHashBefore = string(file_sha256(inputMat));
        bdclose("all");
        sltest.testmanager.close;
        sltest.testmanager.clear;
        sltest.testmanager.clearResults;
        projectPaths = {char(modelFolder), char(fullfile(repoRoot, "requirements")), char(fileparts(harnessFile))};
        addpath(projectPaths{:});
        modelPathCleanup = onCleanup(@() rmpath(projectPaths{:}));

        % 1. MIL configuration: Normal simulation mode in memory only (the saved test file is not edited).
        load_system(char(modelName));
        config = struct('simulationMode', string(get_param(char(modelName), 'SimulationMode')), ...
            'solverType', string(get_param(char(modelName), 'SolverType')), ...
            'solver', string(get_param(char(modelName), 'Solver')), ...
            'fixedStep', string(get_param(char(modelName), 'FixedStep')), ...
            'release', string(version('-release')), 'harness', harnessName, 'scope', scope);
        logMsg("INFO", sprintf("Model %s: mode=%s, solver=%s/%s, step=%s, MATLAB %s.", modelName, config.simulationMode, ...
            config.solverType, config.solver, config.fixedStep, config.release));
        bdclose("all");

        tf = sltest.testmanager.load(testFile);
        suitesObj = tf.getTestSuites;
        for s = 1:numel(suitesObj)
            cases = suitesObj(s).getTestCases;
            for c = 1:numel(cases)
                cases(c).setProperty('SimulationMode', 'Normal');
                cases(c).Enabled = any(string(cases(c).Name) == selectedIds);
            end
        end

        % 2. Execute in Test Manager
        logMsg("INFO", "Running " + numel(selectedIds) + " test case(s) in Test Manager.");
        tStart = tic;
        rs = sltest.testmanager.run;
        runSummary = struct('outcome', string(rs.Outcome), 'duration', toc(tStart));
        logMsg("INFO", sprintf("Test Manager finished in %.0f s: %s.", runSummary.duration, runSummary.outcome));

        % 3. Capture the results
        resultsDir = fullfile(repoRoot, fileparts(char(resultsRel)));
        if ~isfolder(resultsDir), mkdir(resultsDir); end
        sltest.testmanager.exportResults(rs, fullfile(repoRoot, char(resultsRel)));
        resultsFileRel = resultsRel;
        logMsg("INFO", "Results exported: " + resultsRel);

        byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
        fileResults = rs.getTestFileResults;
        suiteResults = fileResults(1).getTestSuiteResults;
        for s = 1:numel(suiteResults)
            caseResults = suiteResults(s).getTestCaseResults;
            for c = 1:numel(caseResults)
                cr = caseResults(c);
                reqIds = strings(0);
                for q = 1:numel(cr.Requirements)
                    reqIds(end + 1) = string(regexp(cr.Requirements(q).description, '^REQ-[A-Za-z0-9-]+', 'match', 'once')); %#ok<AGROW>
                end
                diag = strings(0);
                diag = [diag, flattenMessages(cr.ErrorMessages, "error"), flattenMessages(cr.LogMessages, "log")]; %#ok<AGROW>
                cause = string(cr.CauseOfFailure);
                if ~isempty(cause) && strlength(strjoin(cause, "")) > 0, diag(end + 1) = "cause: " + strjoin(cause, " "); end
                byId(char(cr.Name)) = struct('outcome', string(cr.Outcome), 'suite', string(suiteResults(s).Name), ...
                    'duration', toSeconds(cr.Duration), 'requirements', reqIds, 'diagnostics', diag(strlength(diag) > 0));
            end
        end
        bdclose("all");

        % 4. Independent single-pass simulation: actual versus expected at each line end
        scenarioNames = unique(string({tests.scenario}), "stable");
        sel = tests(string({tests.scenario}) == scenarioNames(1));
        ref = run_reference_simulation(modelName, harnessName, inputMat, sel, dataset.baseSampleTimeSeconds);
        logMsg("INFO", sprintf("Reference simulation: %d cycles logged, stop event %s.", ref.loggedCycles, ref.stopEvent));
        bdclose("all");
        sltest.testmanager.close;

        testHashAfter = string(file_sha256(testFile));
        matHashAfter = string(file_sha256(inputMat));
        modelHashAfter = string(file_sha256(modelFile));

        [results, checks, findings, requirements] = evaluate_mil_results(tests, byId, selectedIds, ref, rs, runSummary, ...
            scope, struct('testBefore', testHashBefore, 'testAfter', testHashAfter, 'matBefore', matHashBefore, ...
            'matAfter', matHashAfter, 'modelBefore', modelHash, 'modelAfter', modelHashAfter), config);
        for f = findings(:)'
            logMsg(upper(f.severity), sprintf("%s %s: %s", f.check, f.location, f.message));
            if f.severity == "error"
                errors(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            else
                warnings(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            end
        end
    catch err
        errors(end + 1) = "MIL execution failed: " + string(err.message);
        logMsg("ERROR", string(getReport(err, "extended", "hyperlinks", "off")));
    end
end

assumptions = [ ...
    "Normal simulation mode (model-in-the-loop) is forced for every test case in memory; the saved test file keeps its Stage 9 settings and is verified byte-identical after the run.", ...
    "Pass or fail comes from Test Manager (custom criteria, exact match, tolerance 0). An independent single-pass simulation of the whole scenario supplies the recorded actual values and must agree with every Test Manager outcome.", ...
    "Requirement verification status is derived from the results of the linked tests (Verified: all tests of the requirement passed; Failed: any failed; Not run: a test did not execute); it is not written back to the requirement set.", ...
    "Release builds must run with RASP_MIL_SCOPE=ALL (default). AFFECTED runs report the unselected tests explicitly as NOT_SELECTED.", ...
    "No failed test has an approved waiver; any failure stops the pipeline (no approvals file exists)."];

% --- Outputs ---
metrics = struct('scope', char(scope), 'testsTotal', numel(results), ...
    'testsSelected', sum([results.selected]), 'passed', sum(string([results.outcome]) == "Passed"), ...
    'failed', sum(string([results.outcome]) == "Failed"), 'notSelected', sum(string([results.outcome]) == "NOT_SELECTED"), ...
    'otherOutcomes', sum(~ismember(string([results.outcome]), ["Passed", "Failed", "NOT_SELECTED"])), ...
    'requirements', numel(requirements), 'requirementsVerified', sum(string([requirements.status]) == "Verified"), ...
    'checks', numel(checks), 'errors', numel(errors), 'warnings', numel(warnings));
status = diagnostic_status(errors, warnings);
out = struct('runId', runId, 'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"), 'status', status, ...
    'modelFile', modelRel, 'modelFileSha256', modelHash, 'testFile', testFileRel, 'resultsFile', resultsFileRel, ...
    'config', config, 'runSummary', runSummary, 'results', results, 'requirements', requirements, 'ref', ref, ...
    'checks', checks, 'findings', findings, 'errors', errors, 'warnings', warnings, 'assumptions', assumptions, ...
    'logFile', logFile, 'metrics', metrics);
write_stage10_outputs(repoRoot, out);
logMsg("INFO", "Stage 10 status: " + status);
fprintf("Stage 10 %s\n", status);
if status == "FAILED"
    fprintf("%s\n", strjoin(errors, newline));
end

function out = flattenMessages(msgs, label)
% Flatten a Test Manager message struct (TestCase text plus Simulation entries) into strings.
out = strings(1, 0);
if isempty(msgs), return; end
if isstruct(msgs)
    if isfield(msgs, "TestCase")
        out = [out, label + ": " + reshape(string(msgs.TestCase), 1, [])];
    end
    if isfield(msgs, "Simulation") && ~isempty(msgs.Simulation)
        for k = 1:numel(msgs.Simulation)
            out(end + 1) = label + ": " + string(jsonencode(msgs.Simulation(k))); %#ok<AGROW>
        end
    end
else
    out = label + ": " + reshape(string(msgs), 1, []);
end
out = out(strlength(out) > strlength(label) + 2);
end

function s = toSeconds(d)
% Test Manager reports durations either as numbers or as duration objects.
if isduration(d), s = seconds(d); else, s = double(d); end
end
