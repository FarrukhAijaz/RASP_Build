function gen = generate_autosar_code(modelFile, outDir, overrides, extraPaths)
%GENERATE_AUTOSAR_CODE Generate AUTOSAR C code and ARXML from a model without touching the model file.
%   The model folder (including its data dictionary) is copied to a temporary folder, the code generation
%   overrides are applied in memory only, slbuild runs on the copy and the results are collected into outDir
%   (source, include, arxml, coder_report, rte_stub). extraPaths (for example the requirements folder, which holds
%   the requirement set linked from the model) are added to the MATLAB path for the build. Returns the model settings, the build output and any error.

modelFolder = fileparts(modelFile);
[~, modelName] = fileparts(modelFile);
gen = struct('modelName', string(modelName), 'settings', struct(), 'overrides', {overrides}, 'validateOutput', "", ...
    'buildOutput', "", 'buildError', "", 'durationSeconds', 0, 'rtwFolder', "");

workDir = tempname;
mkdir(workDir);
originalDir = pwd;
originalPath = path;
cleanup = onCleanup(@() restoreEnvironment(originalDir, originalPath, workDir, modelName));
copyfile(modelFolder, workDir);
addpath(workDir, char(strjoin(extraPaths, pathsep)));
cd(workDir);

tic;
try
    load_system(modelName);
    gen.settings = readSettings(modelName);
    for k = 1:size(overrides, 1)
        set_param(modelName, overrides{k, 1}, overrides{k, 2});
    end
    gen.validateOutput = string(filter_unrelated_plugin_warnings(evalc("autosar.api.validateModel(modelName)")));
    gen.buildOutput = string(filter_unrelated_plugin_warnings(evalc("slbuild(modelName)")));
catch err
    gen.buildError = string(err.message);
    gen.buildOutput = gen.buildOutput + string(getReport(err, "extended", "hyperlinks", "off"));
end
gen.durationSeconds = toc;

rtwFolder = fullfile(workDir, modelName + "_autosar_rtw");
if isfolder(rtwFolder)
    gen.rtwFolder = modelName + "_autosar_rtw";
    collectOutputs(rtwFolder, outDir);
end
end

function settings = readSettings(model)
names = ["SystemTargetFile", "AutosarSchemaVersion", "TargetLang", "SolverType", "Solver", "FixedStep", ...
    "SupportNonFinite", "CodeInterfacePackaging", "ProdHWDeviceType", "GenCodeOnly", "GenerateReport", ...
    "LaunchReport", "ReqsInCode"];
settings = struct();
for n = names
    settings.(char(n)) = string(get_param(model, char(n)));
end
end

function collectOutputs(rtwFolder, outDir)
dirs = ["source", "include", "arxml", "coder_report", "rte_stub"];
for d = dirs
    mkdir(fullfile(outDir, d));
end
copyIfAny(fullfile(rtwFolder, "*.c"), fullfile(outDir, "source"));
copyIfAny(fullfile(rtwFolder, "*.h"), fullfile(outDir, "include"));
copyIfAny(fullfile(rtwFolder, "*.arxml"), fullfile(outDir, "arxml"));
if isfolder(fullfile(rtwFolder, "html"))
    copyfile(fullfile(rtwFolder, "html"), fullfile(outDir, "coder_report"));
end
if isfolder(fullfile(rtwFolder, "stub"))
    copyfile(fullfile(rtwFolder, "stub"), fullfile(outDir, "rte_stub"));
end
end

function copyIfAny(pattern, destination)
if ~isempty(dir(pattern))
    copyfile(pattern, destination);
end
end

function restoreEnvironment(originalDir, originalPath, workDir, modelName)
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
Simulink.data.dictionary.closeAll("-discard");
cd(originalDir);
path(originalPath);
if isfolder(workDir)
    [~, ~] = rmdir(workDir, "s");
end
end
