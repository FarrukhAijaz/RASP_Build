function checks = validate_generated_model(modelFile, elements, activeRequirementIds)
%VALIDATE_GENERATED_MODEL Run the Stage 4 exit-criteria checks on a generated model.
%   Returns a struct array with fields name, passed, detail. The model folder is
%   put on the MATLAB path while checking because the data dictionary is
%   resolved through the path.

[modelDir, modelName] = fileparts(modelFile);
addpath(modelDir);
cleanupPath = onCleanup(@() rmpath(modelDir));

checks = struct('name', {}, 'passed', {}, 'detail', {});

% 1. The model opens and updates (compiles) successfully.
updateOk = true;
detail = "Model loaded and updated without errors.";
try
    load_system(modelFile);
    cleanupModel = onCleanup(@() close_system(modelName, 0));
    set_param(modelName, "SimulationCommand", "update");
catch err
    updateOk = false;
    detail = string(err.message);
end
checks = addCheck(checks, "model_opens_and_updates", updateOk, detail);
if ~updateOk
    return
end

% 2. No unresolved references (variables or library links).
vars = Simulink.findVars(modelName);
unresolved = strings(0);
for i = 1:numel(vars)
    if ~strcmp(vars(i).Source, "data dictionary") && ~strcmp(vars(i).SourceType, "data dictionary")
        unresolved(end + 1) = string(vars(i).Name); %#ok<AGROW>
    end
end
links = find_system(modelName, "LookUnderMasks", "all", "FollowLinks", "off", "LinkStatus", "unresolved");
unresolved = [unresolved, string(links(:))'];
checks = addCheck(checks, "no_unresolved_references", isempty(unresolved), ...
    ifText(isempty(unresolved), "All variables resolve to the data dictionary; no broken links.", ...
    "Unresolved: " + strjoin(unresolved, ", ")));

% 3. No unconnected ports on any block or subsystem level.
unconnected = strings(0);
blocks = find_system(modelName, "LookUnderMasks", "all", "FollowLinks", "on", "Type", "Block");
for i = 1:numel(blocks)
    ph = get_param(blocks{i}, "PortHandles");
    portGroups = {ph.Inport, ph.Outport};
    for g = 1:numel(portGroups)
        for p = portGroups{g}(:)'
            if get_param(p, "Line") == -1
                unconnected(end + 1) = string(blocks{i}); %#ok<AGROW>
            end
        end
    end
end
unconnected = unique(unconnected);
checks = addCheck(checks, "no_unconnected_ports", isempty(unconnected), ...
    ifText(isempty(unconnected), "Every block port is connected.", ...
    "Unconnected ports on: " + strjoin(unconnected, ", ")));

% 4. Every manifest element exists in the model.
missing = strings(0);
for i = 1:numel(elements)
    kind = string(elements(i).kind);
    if any(kind == ["parameter", "state", "transition"]) || isempty(elements(i).sid)
        continue
    end
    try
        Simulink.ID.getHandle(elements(i).sid);
    catch
        missing(end + 1) = string(elements(i).path); %#ok<AGROW>
    end
end
checks = addCheck(checks, "manifest_elements_exist", isempty(missing), ...
    ifText(isempty(missing), "All manifest SIDs resolve to model objects.", ...
    "Missing: " + strjoin(missing, ", ")));

% 5. Manifest maps model elements to requirement IDs in both directions.
mapped = strings(0);
orphans = strings(0);
for i = 1:numel(elements)
    reqs = string(elements(i).requirements(:))';
    mapped = [mapped, reqs]; %#ok<AGROW>
    if isempty(reqs) || any(~ismember(reqs, activeRequirementIds))
        orphans(end + 1) = string(elements(i).path); %#ok<AGROW>
    end
end
uncovered = setdiff(string(activeRequirementIds(:))', unique(mapped));
traceOk = isempty(orphans) && isempty(uncovered);
if traceOk
    detail = "Every element maps to an active requirement and every active requirement is realised.";
else
    detail = "Elements without valid requirement: " + strjoin(orphans, ", ") + ...
        "; requirements without elements: " + strjoin(uncovered, ", ");
end
checks = addCheck(checks, "requirement_mapping_complete", traceOk, detail);
end

function checks = addCheck(checks, name, passed, detail)
checks(end + 1) = struct('name', char(name), 'passed', logical(passed), 'detail', char(detail));
end

function text = ifText(condition, a, b)
if condition
    text = a;
else
    text = b;
end
end
