% run_code_generation.m
% RASP Stage 11 — AUTOSAR C Code Generation
% Generates AUTOSAR C code and ARXML from the approved Simulink model with Embedded Coder / AUTOSAR Blockset,
% compiles it with strict gcc warnings, runs static analysis, checks the ARXML against the AUTOSAR specification
% and the Stage 6 ARXML, and writes the code package, manifest and report. The model file is never modified:
% code generation runs on a temporary copy of the model folder.
%
% Run:
%   matlab -batch "run('pipeline/stage11_autosar_c_code_generation/run_code_generation.m')"
% Optional environment variable:
%   RASP_RUN_ID   override the default run id (RUN-<yyyy>-0001)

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
logFile = fullfile(logDir, sprintf("stage11_%s_%s.log", runId, datestr(now, "yyyymmdd_HHMMSS")));
logFid = fopen(logFile, "w");
logCleanup = onCleanup(@() fclose(logFid));
logMsg = @(level, msg) fprintf(logFid, "%s [%s] %s\n", datestr(now, "yyyy-mm-dd HH:MM:SS"), level, msg);

errors = strings(0);
warnings = strings(0);
checks = struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {});
findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
gen = struct('modelName', "", 'settings', struct(), 'validateOutput', "", 'buildOutput', "", 'buildError', "", ...
    'durationSeconds', 0);
analysis = [];
arxmlSummary = [];
modelRel = "";
modelHash = "";
genDirRel = "";
requirementIds = strings(0);
specVersion = "";
overrides = {'GenCodeOnly', 'on'; 'GenerateReport', 'on'; 'LaunchReport', 'off'; 'ReqsInCode', 'on'};

% --- Gate: Stage 10 must have passed for the complete regression suite on the approved model ---
path10 = fullfile(repoRoot, "artifacts", "stage10", "stage10_status.json");
results10Path = fullfile(repoRoot, "artifacts", "stage10", "mil_test_results.json");
requirement10Path = fullfile(repoRoot, "artifacts", "stage10", "requirement_verification_status.json");
specPath = fullfile(repoRoot, "autosar", "mappings", "autosar_spec.json");
stage6ArxmlDir = fullfile(repoRoot, "autosar", "arxml", "stage6");
stage10 = "MISSING";
if isfile(path10)
    stage10 = string(jsondecode(fileread(path10)).status);
end
if ~any(stage10 == ["PASSED", "WARNING"])
    errors(end + 1) = "STAGE10 status is " + stage10 + "; Stage 11 needs Stage 10 to have passed.";
elseif ~isfile(results10Path) || ~isfile(requirement10Path) || ~isfile(specPath) || ~isfolder(stage6ArxmlDir)
    errors(end + 1) = "The Stage 10 results, the AUTOSAR spec or the Stage 6 ARXML folder is missing.";
end

if isempty(errors)
    try
        results10 = jsondecode(fileread(results10Path));
        requirements10 = jsondecode(fileread(requirement10Path));
        spec = jsondecode(fileread(specPath));
        specVersion = string(spec.specVersion);
        modelRel = string(results10.modelFile);
        modelFile = fullfile(repoRoot, char(modelRel));
        if ~isfile(modelFile)
            errors(end + 1) = "The approved model " + modelRel + " is missing.";
        else
            modelHash = string(file_sha256(modelFile));
            if modelHash ~= string(results10.modelFileSha256)
                errors(end + 1) = "The model changed after Stage 10 (hash differs); re-run Stage 9 and Stage 10 first.";
            end
        end
        if string(results10.metrics.scope) ~= "ALL"
            errors(end + 1) = "Stage 10 ran with scope " + string(results10.metrics.scope) + "; code generation needs the complete regression suite (ALL).";
        end
        if results10.metrics.failed ~= 0 || results10.metrics.requirementsVerified ~= results10.metrics.requirements
            errors(end + 1) = "Stage 10 reports failed tests or requirements that are not verified.";
        end
        requirementIds = string({requirements10.requirements.requirementId});
    catch err
        errors(end + 1) = "Cannot read Stage 11 inputs: " + string(err.message);
    end
end

% --- Generate, compile, analyse ---
if isempty(errors)
    try
        [modelFolder, modelName] = fileparts(modelFile);
        [~, folderBase, folderExt] = fileparts(modelFolder);
        folderName = string(folderBase) + string(folderExt);
        genDir = fullfile(repoRoot, "generated_code", folderName);
        genDirRel = "generated_code/" + string(folderName);
        if isfolder(genDir), rmdir(genDir, "s"); end
        mkdir(genDir);
        logMsg("INFO", "Generating code for " + modelRel + " into " + genDirRel);
        gen = generate_autosar_code(modelFile, genDir, overrides, fullfile(repoRoot, "requirements"));
        logMsg("INFO", sprintf("slbuild finished in %.0f s", gen.durationSeconds));

        approvalsFile = fullfile(repoRoot, "checks", "code_generation", "approved_findings.json");
        approvals = [];
        if isfile(approvalsFile)
            approvals = jsondecode(fileread(approvalsFile)).approvals;
        end
        analysis = analyze_generated_code(genDir, approvals);
        logMsg("INFO", sprintf("Compiled %d file(s); clang-tidy findings: %d", numel(analysis.compile), numel(analysis.tidy.findings)));

        arxmlNames = modelName + ["_component", "_datatype", "_interface", "_implementation"] + ".arxml";
        arxmlSummary = read_arxml_summary(fullfile(genDir, "arxml"), arxmlNames);
        referenceSummary = read_arxml_summary(stage6ArxmlDir, arxmlNames);
        modelHashAfter = string(file_sha256(modelFile));

        [checks, findings] = evaluate_code_generation(struct('gen', gen, 'analysis', analysis, 'spec', spec, ...
            'genDir', genDir, 'arxmlSummary', arxmlSummary, 'referenceSummary', referenceSummary, ...
            'requirementIds', requirementIds, 'modelHashBefore', modelHash, 'modelHashAfter', modelHashAfter));
        for f = findings(:)'
            logMsg(upper(f.severity), sprintf("%s %s: %s", f.check, f.location, f.message));
            if f.severity == "error"
                errors(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            else
                warnings(end + 1) = f.check + " at " + f.location + ": " + f.message; %#ok<SAGROW>
            end
        end
    catch err
        errors(end + 1) = "Code generation failed: " + string(err.message);
        logMsg("ERROR", string(getReport(err, "extended", "hyperlinks", "off")));
    end
end

information = [ ...
    "Code is generated with Embedded Coder and AUTOSAR Blockset on a temporary copy of the model folder; the approved model file is verified byte-identical afterwards. GenCodeOnly, GenerateReport and ReqsInCode are switched on in memory only so that the report and requirement comments are produced.", ...
    "Generated files carry a generation timestamp and model checksum, so their hashes differ between runs; the manifest records the hashes of this run.", ...
    "No approvals file lists accepted static-analysis findings; any finding stops the pipeline."];
limitations = "Compilation uses the stub BSW headers (Platform_Types.h, Std_Types.h, Compiler.h) and the RTE stub that ship with AUTOSAR Blockset; the real RTE and BSW of the target ECU replace them at integration.";
assumptions = [ ...
    "The hardware target is the model's saved device type (" + hardwareTarget(gen) + "); it is a placeholder and must be set to the real ECU before the code is deployed.", ...
    "C99 is assumed as the language standard for the compile check; no project coding standard (for example MISRA C) is configured yet."];
warnings = [warnings, "assumption: " + assumptions];

status = diagnostic_status(errors, warnings);
generatedAt = string(datestr(now, "yyyy-mm-ddTHH:MM:SS"));
logMsg("INFO", "Stage 11 status: " + status);

out = struct('runId', runId, 'generatedAt', generatedAt, 'status', status, 'modelFile', modelRel, ...
    'modelFileSha256', modelHash, 'specVersion', specVersion, 'genDirRel', genDirRel, 'gen', gen, ...
    'analysis', analysis, 'arxmlSummary', arxmlSummary, 'requirementIds', requirementIds, 'checks', checks, ...
    'findings', findings, 'errors', errors, 'warnings', warnings, 'assumptions', assumptions, ...
    'information', information, 'limitations', limitations, ...
    'logFile', string(strrep(logFile, repoRoot + string(filesep), "")), 'overrides', {overrides});
artifacts = write_stage11_outputs(repoRoot, out);
logMsg("INFO", "Wrote " + strjoin(artifacts, ", "));

fprintf("Stage 11 status: %s (%d errors, %d warnings)\n", status, numel(errors), numel(warnings));
for e = errors(:)'
    fprintf("  ERROR: %s\n", e);
end
fprintf("Report: reports/stage11_code_generation_report.md\n");

function t = hardwareTarget(gen)
if isfield(gen.settings, 'ProdHWDeviceType')
    t = string(gen.settings.ProdHWDeviceType);
else
    t = "unknown";
end
end
