function info = build_autosar_model(repoRoot, manifest, spec, logMsg)
%BUILD_AUTOSAR_MODEL Create the AUTOSAR-configured copy of the Stage 4 model.
%   The Stage 4 model is never modified. Its folder is copied to
%   model/autosar/<same folder name>/ (model name unchanged, so SIDs and
%   requirement links stay valid), the AUTOSAR configuration is applied from the
%   spec, and temporary ARXML is generated and copied to autosar/arxml/stage6/.
%   Returns a struct with modelFile, modelFolder, arxmlFolder and arxmlFiles.

modelName = char(manifest.modelName);
srcFolder = fullfile(repoRoot, manifest.modelFolder);
[~, leafName, leafExt] = fileparts(char(srcFolder));
leaf = [leafName leafExt];
dstFolder = fullfile(repoRoot, "model", "autosar", leaf);
arxmlFolder = fullfile(repoRoot, "autosar", "arxml", "stage6");

% Only one model of this name may be loaded, and only one copy may be on the path.
close_everything();
if isfolder(dstFolder), rmdir(dstFolder, "s"); end
mkdir(dstFolder);
for pattern = ["*.slx", "*.sldd", "*.slmx"]
    files = dir(fullfile(srcFolder, pattern));
    for f = files(:)'
        copyfile(fullfile(f.folder, f.name), fullfile(dstFolder, f.name));
    end
end
logMsg("INFO", "Copied Stage 4 model folder to " + dstFolder);

addpath(dstFolder);
pathCleanup = onCleanup(@() rmpath(dstFolder)); %#ok<NASGU>
modelFile = fullfile(dstFolder, modelName + ".slx");

% --- Calibration parameters: dictionary parameters become AUTOSAR internal calibration parameters ---
ddFile = fullfile(dstFolder, string(manifest.dataDictionary));
dd = Simulink.data.dictionary.open(char(ddFile));
section = getSection(dd, "Design Data");
for p = spec.calibrationParameters(:)'
    entry = getEntry(section, char(p.name));
    old = getValue(entry);
    param = AUTOSAR.Parameter;
    param.Value = old.Value;
    param.DataType = old.DataType;
    param.Description = old.Description;
    param.Min = old.Min;
    param.Max = old.Max;
    param.Unit = old.Unit;
    param.CoderInfo.StorageClass = 'Custom';
    param.CoderInfo.CustomStorageClass = char(p.storage);
    setValue(entry, param);
    logMsg("INFO", sprintf("Parameter %s -> AUTOSAR.Parameter (%s).", p.name, p.storage));
end
saveChanges(dd);
close(dd);

% --- Model: AUTOSAR target and default mapping ---
load_system(char(modelFile));
set_param(modelName, "SystemTargetFile", "autosar.tlc");
set_param(modelName, "AutosarSchemaVersion", char(spec.schemaVersion));
set_param(modelName, "GenerateReport", "off");
set_param(modelName, "GenCodeOnly", "on");
autosar.api.create(modelName, "default");
set_param(modelName, "SimulationCommand", "update");

slMap = autosar.api.getSimulinkMapping(modelName);
arProps = autosar.api.getAUTOSARProperties(modelName);

% --- Ports, interfaces and data elements ---
for p = spec.inports(:)'
    mapInport(slMap, char(p.signal), char(p.port), char(p.dataElement), char(spec.dataAccess.inports));
end
for p = spec.outports(:)'
    mapOutport(slMap, char(p.signal), char(p.port), char(p.dataElement), char(spec.dataAccess.outports));
end

% --- Runnables, events and timing ---
mapFunction(slMap, "Initialize", char(spec.runnables.initialize));
mapFunction(slMap, "Periodic", char(spec.runnables.periodic));
componentPath = "/Components/" + string(spec.component.name);
behaviorPath = string(get(arProps, char(componentPath), "Behavior"));
initPath = behaviorPath + "/" + string(spec.runnables.initialize);
initEvents = string(find(arProps, char(componentPath), "InitEvent", "PathType", "FullyQualified"));
if isempty(initEvents)
    add(arProps, char(behaviorPath), "Events", char(spec.initEvent.name), ...
        "Category", "InitEvent", "StartOnEvent", char(initPath));
elseif isscalar(initEvents) && endsWith(initEvents, "/" + string(spec.initEvent.name))
    set(arProps, char(initEvents), "StartOnEvent", char(initPath));
else
    error("RASP:InitEventConflict", "Unexpected initialization events: %s", strjoin(initEvents, ", "));
end
logMsg("INFO", "Initialization event " + string(spec.initEvent.name) + " triggers " + initPath);
events = string(find(arProps, char(componentPath), "TimingEvent", "PathType", "FullyQualified"));
eventPath = events(endsWith(events, "/" + string(spec.timingEvent.name)));
if isscalar(eventPath)
    if abs(get(arProps, char(eventPath), "Period") - spec.timingEvent.periodSeconds) > eps
        set(arProps, char(eventPath), "Period", spec.timingEvent.periodSeconds);
    end
else
    logMsg("WARNING", "Timing event " + string(spec.timingEvent.name) + " not found; left to the validator.");
end

% Capture the validation output without letting it flood the log.
validateOutput = filter_unrelated_plugin_warnings(evalc("autosar.api.validateModel(modelName)"));
logMsg("INFO", "autosar.api.validateModel: " + strtrim(string(validateOutput)));

save_system(modelName);
close_system(modelName, 0);
Simulink.data.dictionary.closeAll("-discard");

% --- Temporary ARXML ---
buildDir = tempname;
mkdir(buildDir);
oldDir = pwd;
dirCleanup = onCleanup(@() cd(oldDir)); %#ok<NASGU>
cd(buildDir);
load_system(char(modelFile));
try
    evalc("slbuild(modelName)");
catch err
    close_system(modelName, 0);
    cd(oldDir);
    rmdir(buildDir, "s");
    rethrow(err);
end
close_system(modelName, 0);

rtwDir = fullfile(buildDir, modelName + "_autosar_rtw");
if isfolder(arxmlFolder), rmdir(arxmlFolder, "s"); end
mkdir(arxmlFolder);
arxmlFiles = strings(0);
for f = dir(fullfile(rtwDir, "*.arxml"))'
    copyfile(fullfile(f.folder, f.name), fullfile(arxmlFolder, f.name));
    arxmlFiles(end + 1) = string(f.name); %#ok<AGROW>
end
cd(oldDir);
rmdir(buildDir, "s");
logMsg("INFO", sprintf("Generated %d ARXML files in %s", numel(arxmlFiles), arxmlFolder));

info = struct('modelFile', char(modelFile), 'modelFolder', char(dstFolder), ...
    'arxmlFolder', char(arxmlFolder), 'arxmlFiles', arxmlFiles, ...
    'validateOutput', strtrim(string(validateOutput)));
end

function close_everything()
bdclose("all");
Simulink.data.dictionary.closeAll("-discard");
end
