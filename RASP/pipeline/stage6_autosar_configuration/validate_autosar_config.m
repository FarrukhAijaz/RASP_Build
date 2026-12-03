function result = validate_autosar_config(info, spec, manifest, trace)
%VALIDATE_AUTOSAR_CONFIG Check the saved AUTOSAR model and the generated ARXML.
%   Everything is read back from the saved model and the ARXML files, not from the
%   builder state. info: struct from build_autosar_model. trace: struct with
%   reqSetPath, requirements, manifestCurrent used to confirm requirement links
%   survived. Returns checks, the resolved mapping and the ARXML summary.

modelName = char(manifest.modelName);
close_models();
addpath(info.modelFolder);
pathCleanup = onCleanup(@() rmpath(info.modelFolder)); %#ok<NASGU>
load_system(info.modelFile);
modelCleanup = onCleanup(@() close_models()); %#ok<NASGU>

checks = struct('name', {}, 'severity', {}, 'passed', {}, 'detail', {});
slMap = autosar.api.getSimulinkMapping(modelName);
arProps = autosar.api.getAUTOSARProperties(modelName);
arxml = read_arxml_summary(info.arxmlFolder, info.arxmlFiles);

% --- Target and schema ---
target = string(get_param(modelName, "SystemTargetFile"));
schema = string(get_param(modelName, "AutosarSchemaVersion"));
checks = add_check(checks, "autosar_target_configured", "error", ...
    target == "autosar.tlc" && schema == string(spec.schemaVersion), ...
    sprintf("system target %s, schema %s (expected autosar.tlc, %s).", target, schema, spec.schemaVersion));

% --- Component ---
componentPath = "/Components/" + string(spec.component.name);
atomic = string(find(arProps, "/", "AtomicComponent", "PathType", "FullyQualified"));
checks = add_check(checks, "component_defined", "error", ...
    any(atomic == componentPath) && any(arxml.components == string(spec.component.name)), ...
    "Application software component " + componentPath + " in model and ARXML.");

% --- Ports and interfaces: every root port is mapped, none is extra ---
rootIn = string(get_param(find_system(modelName, "SearchDepth", 1, "BlockType", "Inport"), "Name"));
rootOut = string(get_param(find_system(modelName, "SearchDepth", 1, "BlockType", "Outport"), "Name"));
mappedPorts = struct('signal', {}, 'direction', {}, 'port', {}, 'dataElement', {}, 'access', {}, 'interface', {});
problems = strings(0);
specIn = string({spec.inports.signal});
specOut = string({spec.outports.signal});
problems = [problems, "root inports not in spec: " + strjoin(setdiff(rootIn(:)', specIn), ", ")];
problems = [problems, "spec inports not in model: " + strjoin(setdiff(specIn, rootIn(:)'), ", ")];
problems = [problems, "root outports not in spec: " + strjoin(setdiff(rootOut(:)', specOut), ", ")];
problems = [problems, "spec outports not in model: " + strjoin(setdiff(specOut, rootOut(:)'), ", ")];
problems = problems(~endsWith(problems, ": "));

for p = spec.inports(:)'
    [port, element, access] = safe_get(@() getInport(slMap, char(p.signal)));
    mappedPorts(end + 1) = struct('signal', string(p.signal), 'direction', "in", 'port', port, ...
        'dataElement', element, 'access', access, 'interface', string(p.interface)); %#ok<AGROW>
    problems = [problems, port_problems(p, port, element, access, string(spec.dataAccess.inports), ...
        arxml.receiverPorts, arxml.interfaces)]; %#ok<AGROW>
end
for p = spec.outports(:)'
    [port, element, access] = safe_get(@() getOutport(slMap, char(p.signal)));
    mappedPorts(end + 1) = struct('signal', string(p.signal), 'direction', "out", 'port', port, ...
        'dataElement', element, 'access', access, 'interface', string(p.interface)); %#ok<AGROW>
    problems = [problems, port_problems(p, port, element, access, string(spec.dataAccess.outports), ...
        arxml.senderPorts, arxml.interfaces)]; %#ok<AGROW>
end
checks = add_check(checks, "ports_and_interfaces_mapped", "error", isempty(problems), ...
    ternary(isempty(problems), sprintf("%d inports and %d outports mapped to ports, Sender-Receiver interfaces and data elements.", ...
    numel(spec.inports), numel(spec.outports)), strjoin(problems, "; ")));

% --- Runnables ---
runnableProblems = strings(0);
mappedRunnables = struct('kind', {}, 'name', {});
for kind = ["initialize", "periodic"]
    simulinkName = ternary(kind == "initialize", "Initialize", "Periodic");
    expected = string(spec.runnables.(kind));
    actual = string(safe_get(@() getFunction(slMap, char(simulinkName))));
    mappedRunnables(end + 1) = struct('kind', kind, 'name', actual); %#ok<AGROW>
    if actual ~= expected
        runnableProblems(end + 1) = sprintf("%s runnable is '%s', expected '%s'", kind, actual, expected); %#ok<AGROW>
    end
    if ~any(arxml.runnables == expected)
        runnableProblems(end + 1) = "runnable " + expected + " missing from ARXML"; %#ok<AGROW>
    end
end
checks = add_check(checks, "runnables_configured", "error", isempty(runnableProblems), ...
    ternary(isempty(runnableProblems), "Initialize and periodic runnables are mapped and present in the ARXML.", ...
    strjoin(runnableProblems, "; ")));

entrypointProblems = validate_autosar_entrypoints(arxml, spec);
checks = add_check(checks, "runnable_events_and_symbols", "error", isempty(entrypointProblems), ...
    ternary(isempty(entrypointProblems), "InitEvent and TimingEvent reference the runnables with matching C symbols.", ...
    strjoin(entrypointProblems, "; ")));

% --- Timing event and sample time ---
ev = arxml.timingEvents(string({arxml.timingEvents.name}) == string(spec.timingEvent.name));
baseStep = str2double(string(get_param(modelName, "FixedStep")));
timingOk = isscalar(ev) && abs(ev.period - spec.timingEvent.periodSeconds) < 1e-9 ...
    && endsWith(string(ev.runnable), "/" + string(spec.runnables.periodic)) ...
    && abs(baseStep - spec.timingEvent.periodSeconds) < 1e-9;
checks = add_check(checks, "timing_event_matches_base_step", "error", timingOk, ...
    sprintf("Timing event %s: period %s s, model base step %g s, expected %g s, triggers %s.", ...
    spec.timingEvent.name, ternary(isscalar(ev), sprintf("%g", ev.period), "n/a"), baseStep, ...
    spec.timingEvent.periodSeconds, spec.runnables.periodic));

% --- AUTOSAR data types ---
neededTypes = unique(string([{spec.inports.dataType}, {spec.outports.dataType}, {spec.calibrationParameters.dataType}]));
missingTypes = setdiff(neededTypes, arxml.implementationTypes);
checks = add_check(checks, "data_types_defined", "error", isempty(missingTypes), ...
    ternary(isempty(missingTypes), "Implementation data types in ARXML: " + strjoin(neededTypes, ", ") + ".", ...
    "missing implementation data types: " + strjoin(missingTypes, ", ")));

% --- Calibration parameters ---
dd = Simulink.data.dictionary.open(fullfile(info.modelFolder, char(manifest.dataDictionary)));
ddCleanup = onCleanup(@() close(dd));
section = getSection(dd, "Design Data");
paramProblems = strings(0);
mappedParams = struct('name', {}, 'storage', {}, 'calibrationAccess', {}, 'initValue', {});
for p = spec.calibrationParameters(:)'
    value = getValue(getEntry(section, char(p.name)));
    storage = "";
    if isa(value, "AUTOSAR.Parameter")
        storage = string(value.CoderInfo.CustomStorageClass);
    end
    row = arxml.parameters(string({arxml.parameters.name}) == string(p.name));
    access = ternary(isscalar(row), string(row.calibrationAccess), "");
    initValue = ternary(isscalar(row), row.initValue, NaN);
    mappedParams(end + 1) = struct('name', string(p.name), 'storage', storage, ...
        'calibrationAccess', access, 'initValue', initValue); %#ok<AGROW>
    expectedAccess = ternary(string(p.calibrationAccess) == "ReadWrite", "READ-WRITE", upper(string(p.calibrationAccess)));
    if storage ~= string(p.storage)
        paramProblems(end + 1) = sprintf("%s storage '%s' (expected %s)", p.name, storage, p.storage); %#ok<AGROW>
    end
    if ~isscalar(row)
        paramProblems(end + 1) = p.name + " missing from ARXML"; %#ok<AGROW>
    elseif access ~= expectedAccess || initValue ~= double(value.Value)
        paramProblems(end + 1) = sprintf("%s ARXML access/init '%s'/%g differ from %s/%g", p.name, access, initValue, ...
            expectedAccess, double(value.Value)); %#ok<AGROW>
    end
end
checks = add_check(checks, "calibration_parameters_mapped", "error", isempty(paramProblems), ...
    ternary(isempty(paramProblems), sprintf("%d calibration parameters in the ARXML with matching access and initial value.", ...
    numel(spec.calibrationParameters)), strjoin(paramProblems, "; ")));

% --- AUTOSAR model validation ---
try
    validateText = strtrim(string(filter_unrelated_plugin_warnings(evalc("autosar.api.validateModel(modelName)"))));
    validateOk = true;
catch err
    validateText = string(err.message);
    validateOk = false;
end
checks = add_check(checks, "autosar_model_validation", "error", validateOk, ...
    "autosar.api.validateModel: " + ternary(strlength(validateText) > 0, validateText, "no issues reported"));

% --- ARXML generation ---
expectedFiles = modelName + ["_component", "_datatype", "_implementation", "_interface"] + ".arxml";
missingFiles = setdiff(expectedFiles, info.arxmlFiles);
badFiles = arxml.badFiles;
checks = add_check(checks, "arxml_generated", "error", isempty(missingFiles) && isempty(badFiles) && arxml.schemaLocation ~= "", ...
    ternary(isempty(missingFiles) && isempty(badFiles), ...
    sprintf("%d ARXML files, all well-formed; schema %s.", numel(info.arxmlFiles), arxml.schemaLocation), ...
    "missing: " + strjoin(missingFiles, ", ") + "; not well-formed: " + strjoin(badFiles, ", ")));

% --- Stage 4 elements preserved ---
lost = strings(0);
blockKinds = ["component", "block", "interface_input", "interface_output"];
for e = manifest.elements(:)'
    kind = string(e.kind);
    try
        if kind == "parameter"
            getEntry(section, extractAfter(string(e.path), "dictionary:"));
        else
            handle = Simulink.ID.getHandle(char(e.sid));
            % States and transitions have descriptive paths, so only blocks are compared by path.
            if any(kind == blockKinds) && ~strcmp(getfullname(handle), char(e.path))
                lost(end + 1) = string(e.path); %#ok<AGROW>
            end
        end
    catch
        lost(end + 1) = string(e.path); %#ok<AGROW>
    end
end
checks = add_check(checks, "stage4_elements_preserved", "error", isempty(lost), ...
    ternary(isempty(lost), sprintf("All %d Stage 4 manifest elements resolve by SID.", numel(manifest.elements)), ...
    "elements lost or moved: " + strjoin(lost, ", ")));

% --- Requirement links survive the copy ---
traceErrors = strings(0);
traceLinks = 0;
try
    close_system(modelName, 0);
    sync_traceability_links(info.modelFile, manifest.elements, trace.reqSetPath, trace.requirements, trace.manifestCurrent);
    traceResult = validate_traceability(info.modelFile, manifest.elements, trace.reqSetPath, trace.requirements, ...
        strings(1, 0), containers.Map('KeyType', 'char', 'ValueType', 'any'), false, trace.manifestCurrent);
    traceLinks = numel(traceResult.links);
    failed = traceResult.checks(~[traceResult.checks.passed] & string({traceResult.checks.severity}) == "error");
    traceErrors = string({failed.name}) + ": " + string({failed.detail});
catch err
    traceErrors = "traceability check failed: " + string(err.message);
end
checks = add_check(checks, "requirement_links_preserved", "error", isempty(traceErrors), ...
    ternary(isempty(traceErrors), sprintf("%d requirement links in the AUTOSAR copy validate against the Stage 4 manifest.", traceLinks), ...
    strjoin(traceErrors, "; ")));

result = struct('checks', checks, 'mappedPorts', mappedPorts, 'mappedRunnables', mappedRunnables, ...
    'mappedParameters', mappedParams, 'arxml', arxml, 'baseStep', baseStep, ...
    'schemaVersion', char(schema), 'traceLinks', traceLinks);
end

function out = port_problems(p, port, element, access, expectedAccess, arxmlPorts, interfaces)
out = strings(0);
signal = string(p.signal);
if port ~= string(p.port) || element ~= string(p.dataElement) || access ~= expectedAccess
    out(end + 1) = sprintf("%s mapped to %s/%s/%s (expected %s/%s/%s)", signal, port, element, access, ...
        p.port, p.dataElement, expectedAccess);
end
if ~any(arxmlPorts == string(p.port))
    out(end + 1) = "port " + string(p.port) + " missing from ARXML";
end
iface = interfaces(string({interfaces.name}) == string(p.interface));
if ~isscalar(iface) || ~any(iface.dataElements == string(p.dataElement))
    out(end + 1) = sprintf("interface %s with data element %s missing from ARXML", p.interface, p.dataElement);
end
end

function varargout = safe_get(fcn)
% Mapping getters throw when nothing is mapped; report that as empty strings.
n = max(nargout, 1);
varargout = cell(1, n);
try
    [varargout{1:n}] = fcn();
catch
    [varargout{1:n}] = deal("<unmapped>");
end
varargout = cellfun(@string, varargout, "UniformOutput", false);
end

function checks = add_check(checks, name, severity, passed, detail)
checks(end + 1) = struct('name', name, 'severity', severity, 'passed', logical(passed), 'detail', char(detail));
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end

function close_models()
bdclose("all");
Simulink.data.dictionary.closeAll("-discard");
end
