% run_model_advisor_checks.m
% RASP Stage 7 — Custom Model Advisor Checks
% Runs the RASP check catalog (checks/model_advisor) on the Stage 6 AUTOSAR model
% through the Simulink Model Advisor, rolls the results up under the check policy
% of pipeline_config.json and writes the result JSON, warnings, failed checks,
% auto-correction log, status JSON, HTML report and Markdown report.
% The model is never saved: no automatic fix is applied unless it is listed in
% checks/model_advisor/approved_fixes.json.
%
% Run:
%   matlab -batch "run('pipeline/stage7_model_advisor_checks/run_model_advisor_checks.m')"
% Optional: set RASP_RUN_ID to override the default run id (RUN-<yyyy>-0001).

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
repoRoot = fileparts(fileparts(stageDir));
checkDir = fullfile(repoRoot, "checks", "model_advisor");
pipelineDir = fullfile(repoRoot, "pipeline");
helperDirs = [string(stageDir), string(checkDir), fullfile(pipelineDir, "stage5_traceability_validation"), ...
    fullfile(pipelineDir, "stage6_autosar_configuration")];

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
logFile = fullfile(logDir, sprintf("stage7_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

errors = strings(0);
warnings = strings(0);
run = [];
ctx = [];

% --- Gate: Stages 4, 5 and 6 must not have failed ---
statusFiles = struct('stage4', "artifacts/stage4/stage4_status.json", 'stage5', "artifacts/stage5/traceability_status.json", ...
    'stage6', "artifacts/stage6/stage6_status.json");
stageStatus = struct();
for name = string(fieldnames(statusFiles))'
    path = fullfile(repoRoot, statusFiles.(name));
    if isfile(path)
        stageStatus.(name) = string(jsondecode(fileread(path)).status);
    else
        stageStatus.(name) = "MISSING";
    end
    if ~any(stageStatus.(name) == ["PASSED", "WARNING"])
        errors(end + 1) = upper(name) + " status is " + stageStatus.(name) + "; Stage 7 needs Stages 4 to 6 to have passed."; %#ok<SAGROW>
    end
end

% --- Inputs ---
if isempty(errors)
    try
        manifest = jsondecode(fileread(fullfile(repoRoot, "artifacts", "stage4", "model_generation_manifest.json")));
        s6 = jsondecode(fileread(fullfile(repoRoot, "artifacts", "stage6", "autosar_configuration_manifest.json")));
        spec = jsondecode(fileread(fullfile(repoRoot, "autosar", "mappings", "autosar_spec.json")));
        reqManifest = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements_manifest.json")));
        allRequirements = jsondecode(fileread(fullfile(repoRoot, "requirements", "requirements.json")));
        active = allRequirements(arrayfun(@(r) strcmp(string(r.Status), "Active"), allRequirements));
        approved = jsondecode(fileread(fullfile(checkDir, "approved_fixes.json")));
        catalog = rasp_load_catalog();
        modelFile = fullfile(repoRoot, char(s6.modelFile));
        if ~isfile(modelFile)
            errors(end + 1) = "The AUTOSAR model " + string(s6.modelFile) + " is missing.";
        end
    catch err
        errors(end + 1) = "Cannot read Stage 7 inputs: " + string(err.message);
    end
end

% --- Prepare the run context and execute Model Advisor ---
if isempty(errors)
    oldDir = pwd;
    workDir = tempname;
    mkdir(workDir);
    dirCleanup = onCleanup(@() cleanup_workdir(oldDir, workDir));
    cd(workDir);
    modelFolder = fileparts(modelFile);
    addpath(char(modelFolder), char(fullfile(repoRoot, "requirements")));
    modelPathCleanup = onCleanup(@() rmpath(char(modelFolder), char(fullfile(repoRoot, "requirements"))));
    modelName = char(manifest.modelName);
    hashBefore = file_sha256(modelFile);
    try
        close_everything();
        logMsg("INFO", "Building ARXML in a temporary folder to test reproducibility.");
        build = rasp_build_arxml(modelFile);
        close_everything();

        logMsg("INFO", "Compiling " + string(modelName) + " to collect data types and sample times.");
        load_system(modelFile);
        compiled = rasp_collect_compiled(modelName);
        arxmlFolder = fullfile(repoRoot, "autosar", "arxml", "stage6");
        [~, arxmlBase, arxmlExt] = fileparts(string({s6.arxmlFiles.file}));
        arxmlNames = arxmlBase + arxmlExt;
        arxml = read_arxml_summary(arxmlFolder, arxmlNames);

        ctx = struct('repoRoot', repoRoot, 'modelName', modelName, 'modelFile', modelFile, 'spec', spec, ...
            'manifest', manifest, 's6', s6, 'requirements', active, 'reqSetPath', fullfile(repoRoot, "requirements", "project_requirements.slreqx"), ...
            'testWorkbook', fullfile(repoRoot, "tests", "test_cases.xlsx"), 'stageStatus', stageStatus, 'compiled', compiled, ...
            'arxml', arxml, 'build', build, 'catalog', catalog, ...
            'manifestCurrent', strcmp(string(manifest.requirementsSourceHash), string(reqManifest.sourceHash)), ...
            'results', containers.Map('KeyType', 'char', 'ValueType', 'any'));
        setappdata(0, "RASP_MA_CONTEXT", ctx);
        appdataCleanup = onCleanup(@() rmappdata(0, "RASP_MA_CONTEXT"));

        reportDir = fullfile(repoRoot, "reports", "stage7_model_advisor");
        if isfolder(reportDir), rmdir(reportDir, "s"); end
        mkdir(reportDir);
        sl_refresh_customizations;
        logMsg("INFO", sprintf("Running %d RASP checks with the Model Advisor.", numel(catalog.checks)));
        maOutput = evalc("run = ModelAdvisor.run({modelName}, cellstr(string({catalog.checks.id})), " + ...
            "'DisplayResults', 'None', 'ReportPath', reportDir, 'ReportName', 'stage7_model_advisor_report', 'Force', 'On');");
        maOutput = filter_unrelated_plugin_warnings(maOutput);
        logMsg("INFO", "Model Advisor finished. " + strtrim(string(maOutput)));
        if bdIsLoaded(modelName) && strcmp(get_param(modelName, "Dirty"), "on")
            warnings(end + 1) = "Model Advisor marked the model as modified; it was not saved.";
        end
        close_everything();
    catch err
        errors(end + 1) = "Model Advisor run failed: " + string(err.message);
        logMsg("ERROR", string(getReport(err, "basic", "hyperlinks", "off")));
    end
    hashAfter = file_sha256(modelFile);
    if ~strcmp(hashBefore, hashAfter)
        errors(end + 1) = "The AUTOSAR model file changed during the run; Stage 7 must not modify the model.";
    end
end

% --- Roll up the results under the check policy ---
results = struct('id', {}, 'group', {}, 'severity', {}, 'title', {}, 'outcome', {}, 'maStatus', {}, 'findings', {});
if isempty(errors) || ~isempty(ctx)
    maStatus = containers.Map('KeyType', 'char', 'ValueType', 'char');
    if ~isempty(run)
        for sr = asCell(run)
            for cr = asCell(sr{1}.CheckResults)
                maStatus(char(cr{1}.CheckID)) = char(cr{1}.Status);
            end
        end
    end
    for entry = catalog.checks(:)'
        id = char(entry.id);
        if isKey(ctx.results, id)
            r = ctx.results(id);
            reported = "not reported";
            if isKey(maStatus, id), reported = string(maStatus(id)); end
            results(end + 1) = struct('id', string(r.id), 'group', string(r.group), 'severity', string(r.severity), ...
                'title', string(r.title), 'outcome', string(r.outcome), 'maStatus', reported, 'findings', r.findings); %#ok<SAGROW>
        else
            errors(end + 1) = "Check " + string(id) + " was not executed by the Model Advisor."; %#ok<SAGROW>
        end
    end
    for r = results(:)'
        logMsg("INFO", sprintf("%s [%s/%s]: %s (Model Advisor: %s)", r.id, r.group, r.severity, upper(r.outcome), r.maStatus));
        for f = r.findings(:)'
            line = r.id + ": " + f.message;
            switch f.status
                case "fail"
                    if r.severity == "mandatory"
                        errors(end + 1) = line; %#ok<SAGROW>
                        logMsg("ERROR", line);
                    else
                        warnings(end + 1) = line; %#ok<SAGROW>
                        logMsg("WARNING", line);
                    end
                case "warning"
                    warnings(end + 1) = line; %#ok<SAGROW>
                    logMsg("WARNING", line);
                otherwise
                    logMsg("INFO", line);
            end
        end
    end
end

% --- Stage 7 assumptions ---
assumptions = [ ...
    "Floating-point data types (double, single) are prohibited for this component because the interface and calibration values are integer or boolean."; ...
    "A missing tests/test_cases.xlsx is a warning here; the workbook is supplied and validated before Stage 8."; ...
    "No automatic fix is approved (checks/model_advisor/approved_fixes.json is empty), so findings are reported with recommendations only."; ...
    "Signal and calibration names must start with the upstream prefixes IP_ or IACCM_ (pipeline_config.json signalPrefixPolicy)."];
if exist("approved", "var") && ~isempty(approved.approvedFixes)
    warnings(end + 1) = "approved_fixes.json lists fix rules, but this release of Stage 7 applies none of them.";
end
for a = assumptions(:)'
    logMsg("INFO", "Operating policy: " + a);
end

status = diagnostic_status(errors, warnings);

if ~isempty(results)
    out = struct('runId', runId, 'generatedAt', datestr(now, "yyyy-mm-ddTHH:MM:SS"), 'status', status, ...
        'catalog', catalog, 'results', results, 'warnings', warnings, 'errors', errors, 'assumptions', assumptions, ...
        'modelFile', string(s6.modelFile), 'modelFileSha256', string(hashAfter), 'logFile', logFile, ...
        'stageStatus', stageStatus);
    write_stage7_outputs(repoRoot, out);
else
    for e = errors(:)'
        logMsg("ERROR", e);
    end
    statusDir = fullfile(repoRoot, "artifacts", "stage7");
    if ~isfolder(statusDir), mkdir(statusDir); end
    fid = fopen(fullfile(statusDir, "stage7_status.json"), "w");
    fwrite(fid, jsonencode(struct('runId', char(runId), 'stage', 'MODEL_ADVISOR_CHECKS', 'status', 'FAILED', ...
        'errors', {cellstr(errors(:))'}, 'warnings', {cellstr(warnings(:))'}, 'artifacts', {{}}, ...
        'metrics', struct(), 'nextStage', ''), "PrettyPrint", true));
    fclose(fid);
end

fprintf("Stage 7 %s\n", status);
if status == "FAILED"
    fprintf(2, "%s\n", strjoin(errors, newline));
    error("RASP:Stage7Failed", "Stage 7 failed; see %s", logFile);
end

function close_everything()
bdclose("all");
Simulink.data.dictionary.closeAll("-discard");
end

function cleanup_workdir(oldDir, workDir)
cd(oldDir);
if isfolder(workDir), rmdir(workDir, "s"); end
end

function c = asCell(x)
%ASCELL Return a 1xN cell row whether x is a cell or an object array.
if iscell(x)
    c = x(:)';
else
    c = num2cell(x(:)');
end
end
