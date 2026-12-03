function receipt = rasp_execute_stage(requestFile)
%RASP_EXECUTE_STAGE Service one sealed supervisor request in a dedicated MCP session.
%   Provision RASP_MCP_SESSION=dedicated and RASP_MCP_SESSION_ID at process startup.
%   This function never provisions or converts a shared MATLAB session.
arguments
    requestFile (1,1) string
end
persistent owner
if string(getenv('RASP_MCP_SESSION')) ~= "dedicated"
    error('RASP:MCP:SharedSession', 'An externally provisioned exclusive RASP MATLAB MCP session is required.');
end
sessionId = string(getenv('RASP_MCP_SESSION_ID'));
if isempty(regexp(sessionId, '^[A-Za-z0-9_-]{1,80}$', 'once'))
    error('RASP:MCP:SessionIdentity', 'Missing or invalid dedicated-session identity.');
end
request = jsondecode(fileread(requestFile));
if string(request.sessionId) ~= sessionId || ~request.dedicatedSessionRequired
    error('RASP:MCP:SessionIdentity', 'Request does not belong to this dedicated session.');
end
allowed = [ ...
    "stage0_project_initialization/validate_stage0", ...
    "stage1_requirements_ingestion/ingest_requirements", ...
    "stage2_requirements_management/create_update_requirements_set", ...
    "stage3_quality_and_change_analysis/analyze_requirements", ...
    "stage4_model_creation/generate_model", ...
    "stage5_traceability_validation/check_traceability", ...
    "stage6_autosar_configuration/configure_autosar", ...
    "stage7_model_advisor_checks/run_model_advisor_checks", ...
    "stage8_test_input_validation/run_test_input_validation", ...
    "stage9_test_suite_and_harness/run_test_suite_creation", ...
    "stage10_model_in_the_loop_testing/run_mil_testing", ...
    "stage11_autosar_c_code_generation/run_code_generation", ...
    "stage12_software_in_the_loop_testing/run_sil_testing"];
if ~isscalar(request.stage) || request.stage ~= fix(request.stage) || request.stage < 0 || request.stage > 12 || ...
        string(request.entrypoint) ~= "pipeline/" + allowed(request.stage + 1) + ".m"
    error('RASP:MCP:Entrypoint', 'Request entrypoint is not a native allowlisted MATLAB stage.');
end
runtimeDirectory = string(fileparts(mfilename('fullpath')));
if runtimeDirectory ~= string(fullfile(request.workspace, 'agents', 'runtime'))
    error('RASP:MCP:Workspace', 'Load this dispatcher from the isolated request workspace.');
end
if isempty(owner)
    project = matlab.project.currentProject;
    diagrams = find_system('SearchDepth', 0, 'Type', 'block_diagram');
    dictionaries = Simulink.data.dictionary.getOpenDictionaryPaths();
    if ~isempty(project) || ~isempty(diagrams) || ~isempty(dictionaries)
        error('RASP:MCP:OccupiedSession', 'First admission requires no open project, models, libraries, or dictionaries.');
    end
    owner = struct('sessionId', sessionId, 'runDirectory', string(request.runDirectory));
elseif owner.sessionId ~= sessionId || owner.runDirectory ~= string(request.runDirectory)
    error('RASP:MCP:SessionLease', 'A dedicated MATLAB process serves only one RASP run; provision a new session.');
end
transport = fullfile(runtimeDirectory, 'mcp-transport.mjs');
matlabPid = feature('getpid');
invokeTransport(transport, 'claim', requestFile, sessionId, matlabPid);
oldFolder = pwd;
oldPath = path;
oldRun = getenv('RASP_RUN_ID');
oldScope = getenv('RASP_MIL_SCOPE');
oldFileGen = Simulink.fileGenControl('getConfig');
cleanup = onCleanup(@() restoreContext(oldFolder, oldPath, oldRun, oldScope, oldFileGen));
exitCode = 0;
try
    setenv('RASP_RUN_ID', char(request.runId));
    setenv('RASP_MIL_SCOPE', 'ALL');
    cd(request.workspace);
    diary(fullfile(fileparts(requestFile), 'matlab.log'));
    diaryCleanup = onCleanup(@() diary('off'));
    executeScript(fullfile(request.workspace, request.entrypoint));
    clear diaryCleanup
catch exception
    exitCode = 1;
    fprintf(2, '%s\n', getReport(exception, 'extended', 'hyperlinks', 'off'));
end
% Completion is published only after the script's cleanup and context restoration.
clear diaryCleanup
restoreContext(oldFolder, oldPath, oldRun, oldScope, oldFileGen);
clear cleanup
receipt = invokeTransport(transport, 'complete', requestFile, sessionId, matlabPid, exitCode);
end

function executeScript(entrypoint)
run(entrypoint);
end

function output = invokeTransport(transport, operation, requestFile, sessionId, matlabPid, exitCode)
if nargin < 6
    suffix = "";
else
    suffix = " " + string(exitCode);
end
command = "node " + shellQuote(transport) + " " + operation + " " + shellQuote(requestFile) + ...
    " " + shellQuote(sessionId) + " " + string(matlabPid) + suffix;
[status, text] = system(command);
if status ~= 0
    error('RASP:MCP:Transport', '%s', strtrim(text));
end
output = jsondecode(text);
end

function quoted = shellQuote(value)
quoted = "'" + replace(string(value), "'", "'" + char(34) + "'" + char(34) + "'") + "'";
end

function restoreContext(folder, savedPath, runId, scope, fileGen)
cd(folder);
path(savedPath);
setenv('RASP_RUN_ID', runId);
setenv('RASP_MIL_SCOPE', scope);
Simulink.fileGenControl('setConfig', 'config', fileGen);
end
