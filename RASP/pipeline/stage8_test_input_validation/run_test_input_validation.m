% run_test_input_validation.m
% RASP Stage 8 — Excel Test Input Validation
% Reads tests/test_cases.xlsx (Simulink Test Excel scenario layout), validates sheet
% structure, signals against the AUTOSAR model, requirement references, data types,
% timing and expected values, and writes the validation report, the normalized test
% dataset and the test-to-requirement mapping. The model is only read, never saved.
%
% Run:
%   matlab -batch "run('pipeline/stage8_test_input_validation/run_test_input_validation.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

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
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage8_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

maxCycles = 100000;
testTypes = ["functional", "boundary", "robustness", "regression", "other"];
workbookFile = fullfile(repoRoot, "tests", "test_cases.xlsx");

errors = strings(0);
warnings = strings(0);
result = [];
stageStatus = struct();
modelRel = "";
modelHash = "";
workbookHash = "";

% --- Gate: Stage 7 must not have failed ---
path7 = fullfile(repoRoot, "artifacts", "stage7", "stage7_status.json");
if isfile(path7)
    stageStatus.stage7 = string(jsondecode(fileread(path7)).status);
else
    stageStatus.stage7 = "MISSING";
end
if ~any(stageStatus.stage7 == ["PASSED", "WARNING"])
    errors(end + 1) = "STAGE7 status is " + stageStatus.stage7 + "; Stage 8 needs Stage 7 to have passed.";
end
if isempty(errors) && ~isfile(workbookFile)
    errors(end + 1) = "The test workbook tests/test_cases.xlsx does not exist.";
end

% --- Inputs ---
if isempty(errors)
    try
        s6 = jsondecode(fileread(fullfile(repoRoot, "artifacts", "stage6", "autosar_configuration_manifest.json")));
        spec = jsondecode(fileread(fullfile(repoRoot, "autosar", "mappings", "autosar_spec.json")));
        modelSpec = jsondecode(fileread(fullfile(repoRoot, "model", "spec", "model_spec.json")));
        config = jsondecode(fileread(fullfile(repoRoot, "pipeline", "pipeline_config.json")));
        allRequirements = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements.json")));
        active = allRequirements(arrayfun(@(r) strcmp(string(r.Status), "Active"), allRequirements));
        modelFile = fullfile(repoRoot, char(s6.modelFile));
        modelRel = string(s6.modelFile);
        if ~isfile(modelFile)
            errors(end + 1) = "The AUTOSAR model " + modelRel + " is missing.";
        end
    catch err
        errors(end + 1) = "Cannot read Stage 8 inputs: " + string(err.message);
    end
end

% --- Read model ports and validate the workbook ---
if isempty(errors)
    try
        modelHash = string(file_sha256(modelFile));
        workbookHash = string(file_sha256(workbookFile));
        modelPorts = read_model_ports(modelFile, repoRoot, spec);
        logMsg("INFO", sprintf("Model ports read: %d inports, %d outports.", ...
            sum([modelPorts.direction] == "Inport"), sum([modelPorts.direction] == "Outport")));
        wb = read_test_workbook(workbookFile);
        logMsg("INFO", sprintf("Workbook read: %d sheet(s).", numel(wb.sheets)));
        ctx = struct('modelPorts', modelPorts, 'spec', spec, 'requirements', active, 'allRequirements', allRequirements, ...
            'baseSampleTime', modelSpec.baseSampleTime, 'testIdPattern', ...
            "^TC-(REQ-[A-Z]+-\d{3})-\d{2}$", 'maxCycles', maxCycles, 'testTypes', testTypes);
        result = validate_test_workbook(wb, ctx);
        for f = result.findings(:)'
            logMsg(upper(f.severity), sprintf("%s %s: %s", f.check, f.location, f.message));
            if f.severity == "error"
                errors(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            else
                warnings(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            end
        end
        if modelHash ~= string(file_sha256(modelFile))
            errors(end + 1) = "The model file changed during Stage 8; it must be read-only.";
        end
    catch err
        errors(end + 1) = "Stage 8 execution failed: " + string(err.message);
        logMsg("ERROR", string(getReport(err, "basic", "hyperlinks", "off")));
    end
end

assumptions = [ ...
    "The workbook uses the Simulink Test Excel scenario layout (sheet Scenario_<n>, 8 header rows, data from row 9); this single-sheet layout replaces the multi-sheet layout suggested in Script.md.";
    "Test lines run top to bottom as one continuous timeline from the model's initial state; state persists between lines.";
    "Repeat is the number of base-rate cycles a line is held; duration = Repeat x model_spec.json baseSampleTime. The task rate itself remains an unresolved model assumption.";
    "Expected outputs are asserted on the last cycle of each line with tolerance 0, because all signals are integer or boolean and the format has no tolerance column.";
    "The Trace column holds the test ID (TC-<REQ-ID>-<NN>); the requirement is encoded in it. The test type is the Notes prefix before the first colon (Functional, Boundary, Robustness, Regression, Other).";
    "Data type limits come from the model port data types (uint8 0..255, boolean 0/1); the AUTOSAR spec is used when a port inherits its type."];
status = diagnostic_status(errors, warnings);
logMsg("INFO", "Stage 8 status: " + status);

if ~isempty(result)
    out = struct('runId', runId, 'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"), 'status', status, ...
        'workbook', "tests/test_cases.xlsx", 'workbookSha256', workbookHash, 'modelFile', modelRel, ...
        'modelFileSha256', modelHash, 'result', result, 'warnings', warnings, 'errors', errors, ...
        'assumptions', assumptions, 'logFile', logFile, 'stageStatus', stageStatus, 'baseSampleTime', modelSpec.baseSampleTime);
    write_stage8_outputs(repoRoot, out);
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    statusDir = fullfile(repoRoot, "artifacts", "stage8");
    if ~isfolder(statusDir), mkdir(statusDir); end
    fid = fopen(fullfile(statusDir, "stage8_status.json"), "w");
    fwrite(fid, jsonencode(struct('runId', char(runId), 'stage', 'TEST_INPUT_VALIDATION', 'status', 'FAILED', ...
        'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, 'artifacts', {{}}, ...
        'metrics', struct(), 'nextStage', ''), "PrettyPrint", true));
    fclose(fid);
end

fprintf("Stage 8 %s\n", status);
if status == "FAILED"
    fprintf(2, "%s\n", strjoin(errors, newline));
    error("RASP:Stage8Failed", "Stage 8 failed; see %s", logFile);
end
