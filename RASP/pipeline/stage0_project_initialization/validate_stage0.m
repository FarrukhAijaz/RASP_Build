% validate_stage0.m
% Checks RASP Stage 0 exit criteria and writes reports/stage0_initial_project_report.md
%
% Run after init_project.m, e.g.:
%   matlab -batch "run('pipeline/stage0_project_initialization/validate_stage0.m')"

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
pipelineDir = fileparts(stageDir);
repoRoot = fileparts(pipelineDir);

results = struct('criterion', {}, 'status', {}, 'detail', {});

% 1. Project opens successfully
try
    prj = openProject(repoRoot);
    results(end+1) = struct('criterion', "Project opens successfully", ...
        'status', "PASS", 'detail', sprintf("Project '%s' opened at %s", prj.Name, repoRoot));
catch openError
    results(end+1) = struct('criterion', "Project opens successfully", ...
        'status', "FAIL", 'detail', string(openError.message));
end

% 2. Required toolboxes are available
requiredProducts = ["Simulink", "Requirements Toolbox", "Simulink Test", ...
    "Simulink Check", "Stateflow", "AUTOSAR Blockset", "Simulink Coder", ...
    "Embedded Coder", "Simulink Coverage", "Simulink Report Generator", ...
    "MATLAB Report Generator"];
verInfo = ver;
installed = string({verInfo.Name});
foundMask = ismember(requiredProducts, installed);
toolboxDetail = sprintf("Installed: %s", strjoin(requiredProducts(foundMask), ", "));
if all(foundMask)
    results(end+1) = struct('criterion', "Required toolboxes are available", ...
        'status', "PASS", 'detail', toolboxDetail);
else
    missing = requiredProducts(~foundMask);
    results(end+1) = struct('criterion', "Required toolboxes are available", ...
        'status', "FAIL", 'detail', sprintf("%s | Missing: %s", toolboxDetail, strjoin(missing, ", ")));
end

% 3. Git revision is recorded
[gitStatus, gitOutput] = system(sprintf('git -C "%s" rev-parse HEAD', repoRoot));
gitRevision = strtrim(string(gitOutput));
if gitStatus == 0 && strlength(gitRevision) > 0
    results(end+1) = struct('criterion', "Git revision is recorded", ...
        'status', "PASS", 'detail', sprintf("HEAD = %s", gitRevision));
else
    gitRevision = "";
    results(end+1) = struct('criterion', "Git revision is recorded", ...
        'status', "FAIL", 'detail', "No commits found yet (git rev-parse HEAD failed).");
end

% 4. Configuration validates successfully
configPath = fullfile(repoRoot, "pipeline", "pipeline_config.json");
try
    config = jsondecode(fileread(configPath));
    requiredGroups = ["requirementsTraceability", "modelArchitecture", "autosarCompliance", ...
        "namingConventions", "dataTypes", "sampleTimesAndTiming", "stateflowRules", ...
        "codeGenerationCompatibility", "testReadiness", "safetyAndProjectRules"];
    configGroups = string(fieldnames(config.checkPolicy.checkGroups));
    missingGroups = requiredGroups(~ismember(requiredGroups, configGroups));

    missingFields = strings(0);
    if ~isfield(config, 'project') || ~isfield(config.project, 'name') || strlength(string(config.project.name)) == 0
        missingFields(end+1) = "project.name"; %#ok<AGROW>
    end
    if ~isfield(config, 'release') || ~isfield(config.release, 'matlabRelease')
        missingFields(end+1) = "release.matlabRelease"; %#ok<AGROW>
    end
    if ~isfield(config, 'modelTemplate') || ~isfield(config.modelTemplate, 'version')
        missingFields(end+1) = "modelTemplate.version"; %#ok<AGROW>
    end

    if isempty(missingGroups) && isempty(missingFields)
        results(end+1) = struct('criterion', "Configuration validates successfully", ...
            'status', "PASS", 'detail', sprintf("pipeline_config.json parsed; project=%s, release=%s", ...
            string(config.project.name), string(config.release.matlabRelease)));
    else
        results(end+1) = struct('criterion', "Configuration validates successfully", ...
            'status', "FAIL", 'detail', sprintf("Missing fields: %s | Missing check groups: %s", ...
            strjoin(missingFields, ", "), strjoin(missingGroups, ", ")));
    end
catch configError
    results(end+1) = struct('criterion', "Configuration validates successfully", ...
        'status', "FAIL", 'detail', string(configError.message));
end

% Write report
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(reportDir)
    mkdir(reportDir);
end
reportPath = fullfile(reportDir, "stage0_initial_project_report.md");

allStatuses = [results.status];
overallPass = all(allStatuses == "PASS");
if overallPass
    overallText = "PASSED";
else
    overallText = "FAILED";
end

fid = fopen(reportPath, "w");
cleanupObj = onCleanup(@() fclose(fid));
fprintf(fid, "# RASP Stage 0 — Initial Project Report\n\n");
fprintf(fid, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fid, "- Project: RASP\n");
fprintf(fid, "- MATLAB release: %s\n", version('-release'));
if strlength(gitRevision) > 0
    fprintf(fid, "- Git revision: %s\n", gitRevision);
end
fprintf(fid, "\n## Exit Criteria\n\n");
fprintf(fid, "| Criterion | Status | Detail |\n");
fprintf(fid, "|---|---|---|\n");
for i = 1:numel(results)
    fprintf(fid, "| %s | %s | %s |\n", results(i).criterion, results(i).status, results(i).detail);
end
fprintf(fid, "\n## Overall Status: %s\n", overallText);
clear cleanupObj

fprintf("Stage 0 validation %s. Report written to %s\n", overallText, reportPath);
