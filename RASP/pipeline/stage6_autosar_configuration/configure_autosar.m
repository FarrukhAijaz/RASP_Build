% configure_autosar.m
% RASP Stage 6 — AUTOSAR Classic Configuration
% Creates an AUTOSAR-configured copy of the Stage 4 model from
% autosar/mappings/autosar_spec.json, generates temporary ARXML, validates the
% mapping and writes the configuration manifest, mapping report and status JSON.
%
% Run:
%   matlab -batch "run('pipeline/stage6_autosar_configuration/configure_autosar.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
addpath(stageDir, fullfile(repoRoot, "pipeline", "stage5_traceability_validation"));

runId = getenv("RASP_RUN_ID");
if isempty(runId)
    runId = sprintf("RUN-%s-0001", datestr(now, "yyyy"));
end
runId = string(runId);
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage6_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

errors = strings(0);
warnings = strings(0);
result = [];
info = [];

% --- Gate: Stage 5 must not have failed ---
stage5StatusPath = fullfile(repoRoot, "artifacts", "stage5", "traceability_status.json");
manifestPath = fullfile(repoRoot, "artifacts", "stage4", "model_generation_manifest.json");
specPath = fullfile(repoRoot, "autosar", "mappings", "autosar_spec.json");
if ~isfile(stage5StatusPath) || ~isfile(manifestPath)
    errors(end + 1) = "Stage 5 status or Stage 4 manifest is missing; run Stages 4 and 5 first.";
else
    stage5 = jsondecode(fileread(stage5StatusPath));
    if ~any(string(stage5.status) == ["PASSED", "WARNING"])
        errors(end + 1) = "Stage 5 status is " + string(stage5.status) + ".";
    end
end
if ~isfile(specPath)
    errors(end + 1) = "AUTOSAR spec autosar/mappings/autosar_spec.json is missing.";
end

if isempty(errors)
    try
        manifest = jsondecode(fileread(manifestPath));
        spec = jsondecode(fileread(specPath));
        reqManifest = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements_manifest.json")));
        allRequirements = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements.json")));
        active = allRequirements(arrayfun(@(r) strcmp(string(r.Status), "Active"), allRequirements));
        reqSetPath = fullfile(repoRoot, "requirements", "project_requirements.slreqx");
        trace = struct('reqSetPath', reqSetPath, 'requirements', active, ...
            'manifestCurrent', strcmp(string(manifest.requirementsSourceHash), string(reqManifest.sourceHash)));
        if string(spec.component.name) ~= string(manifest.modelName)
            errors(end + 1) = "Spec component '" + string(spec.component.name) + "' differs from model '" + string(manifest.modelName) + "'.";
        end
    catch err
        errors(end + 1) = "Cannot read Stage 6 inputs: " + string(err.message);
    end
end

if isempty(errors)
    % The requirement set and data dictionary are resolved through the MATLAB path.
    addpath(fileparts(reqSetPath));
    pathCleanup = onCleanup(@() rmpath(fileparts(reqSetPath)));
    try
        logMsg("INFO", "Building AUTOSAR model from " + specPath);
        info = build_autosar_model(repoRoot, manifest, spec, logMsg);
        result = validate_autosar_config(info, spec, manifest, trace);
    catch err
        errors(end + 1) = "AUTOSAR configuration failed: " + string(err.message);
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
    for a = string(spec.assumptions(:))'
        logMsg("WARNING", "Assumption: " + a);
        warnings(end + 1) = "assumption: " + a; %#ok<SAGROW>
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
        'spec', spec, 'manifest', manifest, 'info', info, 'result', result, ...
        'warnings', warnings, 'errors', errors, 'logFile', logFile, 'status', status);
    write_stage6_outputs(repoRoot, ctx);
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    statusDir = fullfile(repoRoot, "artifacts", "stage6");
    if ~isfolder(statusDir), mkdir(statusDir); end
    fid = fopen(fullfile(statusDir, "stage6_status.json"), "w");
    fwrite(fid, jsonencode(struct('runId', char(runId), 'stage', 'AUTOSAR_CONFIGURATION', 'status', 'FAILED', ...
        'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, 'artifacts', {{}}, ...
        'metrics', struct(), 'nextStage', ''), "PrettyPrint", true));
    fclose(fid);
end

fprintf("Stage 6 %s\n", status);
if status == "FAILED"
    fprintf(2, "%s\n", strjoin(errors, newline));
    error("RASP:Stage6Failed", "Stage 6 failed; see %s", logFile);
end
