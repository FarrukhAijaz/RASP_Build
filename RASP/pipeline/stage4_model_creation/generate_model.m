% generate_model.m
% RASP Stage 4 — Model Creation or Model Update
% Applies model/spec/model_spec.json to the approved model template with the
% deterministic generator, validates the result against the Stage 4 exit
% criteria and writes the manifest, reports and stage status.
%
% Run:
%   matlab -batch "run('pipeline/stage4_model_creation/generate_model.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
addpath(stageDir);

config = jsondecode(fileread(fullfile(repoRoot, "pipeline", "pipeline_config.json")));
runId = getenv("RASP_RUN_ID");
if isempty(runId)
    runId = sprintf("RUN-%s-0001", datestr(now, "yyyy"));
end
runId = string(runId);
startStamp = datestr(now, "yyyymmdd_HHMMSS");
logDir = fullfile(repoRoot, "logs");
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir, sprintf("stage4_%s_%s.log", runId, startStamp));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

errors = strings(0);
warnings = strings(0);
checks = struct('name', {}, 'passed', {}, 'detail', {});
elements = struct('path', {}, 'sid', {}, 'kind', {}, 'requirements', {});
modelFile = "";
modelFolder = "";

% --- Gate: Stage 3 must have passed ---
stage3Report = fullfile(repoRoot, "reports", "stage3_requirements_quality_report.md");
if ~isfile(stage3Report) || ~contains(fileread(stage3Report), "Overall Status: PASSED")
    errors(end + 1) = "Stage 3 requirements quality report is missing or not PASSED.";
end

% --- Inputs ---
requirements = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements.json")));
isActive = arrayfun(@(r) strcmp(string(r.Status), "Active"), requirements);
activeIds = cellstr(string({requirements(isActive).RequirementID}));
reqManifest = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements_manifest.json")));
sourceHash = string(reqManifest.sourceHash);
spec = jsondecode(fileread(fullfile(repoRoot, "model", "spec", "model_spec.json")));
templatePath = fullfile(repoRoot, "model", "template", ...
    sprintf("rasp_model_template_%s.slx", strrep(config.modelTemplate.version, ".", "_")));
if ~isfile(templatePath)
    errors(end + 1) = "Approved model template not found: " + string(templatePath);
end

% --- Spec gate ---
if isempty(errors)
    findings = validate_model_spec(spec, activeIds, config.modelTemplate.version);
    for f = findings(:)'
        errors(end + 1) = "Spec: " + f; %#ok<SAGROW>
    end
end

% --- Generate ---
if isempty(errors)
    folderName = sprintf("%s_v%s_%s", spec.modelName, spec.specVersion, extractBefore(sourceHash, 9));
    modelFolder = fullfile(repoRoot, "model", "generated", folderName);
    if isfolder(modelFolder)
        rmdir(modelFolder, "s");
    end
    try
        logMsg("INFO", "Generating model into " + modelFolder);
        elements = build_model_from_spec(spec, templatePath, modelFolder);
        modelFile = fullfile(modelFolder, spec.modelName + ".slx");
    catch err
        errors(end + 1) = "Model generation failed: " + string(err.message);
    end
end

% --- Validate ---
if isempty(errors)
    checks = validate_generated_model(modelFile, elements, activeIds);
    for c = checks
        level = "INFO";
        if ~c.passed
            level = "ERROR";
            errors(end + 1) = "Check failed: " + string(c.name) + " - " + string(c.detail); %#ok<SAGROW>
        end
        logMsg(level, c.name + ": " + c.detail);
    end
    for a = string(spec.assumptions(:))'
        warnings(end + 1) = "Assumption: " + a; %#ok<SAGROW>
    end
end

% --- Outputs ---
previousPath = fullfile(repoRoot, "artifacts", "stage4", "model_generation_manifest.json");
previousManifest = [];
if isfile(previousPath)
    previousManifest = jsondecode(fileread(previousPath));
end
if isempty(errors)
    ctx = struct('runId', runId, 'spec', spec, 'elements', elements, 'checks', checks, ...
        'modelFolder', modelFolder, 'modelFile', modelFile, 'sourceHash', sourceHash, ...
        'previousManifest', previousManifest, 'activeIds', {activeIds}, ...
        'warnings', warnings, 'errors', errors, 'logFile', logFile, ...
        'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"));
    write_stage4_outputs(repoRoot, ctx);
    logMsg("INFO", "Stage 4 outputs written.");
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    failure = struct('runId', char(runId), 'stage', 'MODEL_CREATION', 'status', 'FAILED', ...
        'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, ...
        'artifacts', {{}}, 'metrics', struct(), 'nextStage', '');
    statusDir = fullfile(repoRoot, "artifacts", "stage4");
    if ~isfolder(statusDir), mkdir(statusDir); end
    statusFid = fopen(fullfile(statusDir, "stage4_status.json"), "w");
    fwrite(statusFid, jsonencode(failure, "PrettyPrint", true));
    fclose(statusFid);
end

if isempty(errors)
    fprintf("Stage 4 PASSED: %s\n", modelFile);
else
    fprintf(2, "Stage 4 FAILED:\n%s\n", strjoin(errors, newline));
    error("RASP:Stage4Failed", "Stage 4 failed; see %s", logFile);
end
