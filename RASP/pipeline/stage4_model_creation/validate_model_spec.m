function findings = validate_model_spec(spec, activeRequirementIds, templateVersion)
%VALIDATE_MODEL_SPEC Check the structured model spec before generation.
%   Returns a string array of blocking findings (empty when the spec is valid):
%   template version, supported component kinds, signal resolution, parameter
%   references, and requirement coverage in both directions.

SUPPORTED_KINDS = ["any_equal", "all_not_equal", "consecutive_counter", "valid_invalid_chart"];
SUPPORTED_TYPES = ["boolean", "uint8", "uint16", "uint32", "int8", "int16", "int32", "single", "double"];

findings = strings(0);

if string(spec.templateVersion) ~= string(templateVersion)
    findings(end + 1) = "Spec targets template " + string(spec.templateVersion) + ...
        " but pipeline_config.json supports " + string(templateVersion) + ".";
end
if ~isvarname(spec.modelName)
    findings(end + 1) = "modelName '" + string(spec.modelName) + "' is not a valid Simulink model name.";
end
if ~isempty(regexp(spec.modelName, '[A-Z]', 'once'))
    findings(end + 1) = "modelName '" + string(spec.modelName) + "' violates the snake_case file naming rule.";
end

inputNames = string({spec.interface.inputs.name});
outputNames = string({spec.interface.outputs.name});
paramNames = string({spec.parameters.name});
allNames = [inputNames, outputNames, paramNames];
if numel(unique(allNames)) ~= numel(allNames)
    findings(end + 1) = "Interface and parameter names must be unique.";
end
for name = allNames
    if ~isvarname(name)
        findings(end + 1) = "'" + name + "' is not a valid identifier."; %#ok<AGROW>
    end
end

typed = [num2cell(spec.interface.inputs(:)); num2cell(spec.interface.outputs(:)); num2cell(spec.parameters(:))];
for i = 1:numel(typed)
    if ~any(SUPPORTED_TYPES == string(typed{i}.dataType))
        findings(end + 1) = "Unsupported data type '" + string(typed{i}.dataType) + "' for " + string(typed{i}.name) + "."; %#ok<AGROW>
    end
end

% Components must be listed in dependency order so signals resolve.
available = inputNames;
producedOutputs = strings(0);
components = spec_components(spec);
for i = 1:numel(components)
    comp = components{i};
    if ~any(SUPPORTED_KINDS == string(comp.kind))
        findings(end + 1) = "Component " + string(comp.id) + ": unsupported kind '" + string(comp.kind) + "'."; %#ok<AGROW>
    end
    for sig = string(comp.inputs(:))'
        if ~any(available == sig)
            findings(end + 1) = "Component " + string(comp.id) + ": input '" + sig + "' is not an interface input or an earlier component output."; %#ok<AGROW>
        end
    end
    for fieldName = ["compareParameter", "thresholdParameter"]
        if isfield(comp, fieldName) && ~any(paramNames == string(comp.(fieldName)))
            findings(end + 1) = "Component " + string(comp.id) + ": parameter '" + string(comp.(fieldName)) + "' is not declared."; %#ok<AGROW>
        end
    end
    if any(available == string(comp.output))
        findings(end + 1) = "Component " + string(comp.id) + ": output '" + string(comp.output) + "' is already defined."; %#ok<AGROW>
    end
    available(end + 1) = string(comp.output); %#ok<AGROW>
    producedOutputs(end + 1) = string(comp.output); %#ok<AGROW>
end
for name = outputNames
    if ~any(producedOutputs == name)
        findings(end + 1) = "Interface output '" + name + "' is not produced by any component."; %#ok<AGROW>
    end
end

% Requirement coverage, both directions.
specIds = collectRequirementIds(spec);
for id = specIds
    if ~any(activeRequirementIds == id)
        findings(end + 1) = "Spec references " + id + ", which is not an Active requirement."; %#ok<AGROW>
    end
end
for id = activeRequirementIds(:)'
    if ~any(specIds == id)
        findings(end + 1) = "Active requirement " + id + " is not mapped to any model component."; %#ok<AGROW>
    end
end
for i = 1:numel(components)
    if isempty(components{i}.requirements)
        findings(end + 1) = "Component " + string(components{i}.id) + " has no requirement mapping."; %#ok<AGROW>
    end
end
end

function ids = collectRequirementIds(spec)
ids = string(spec.rootComponent.requirements(:))';
groups = {num2cell(spec.interface.inputs), num2cell(spec.interface.outputs), ...
    num2cell(spec.parameters), spec_components(spec)};
for g = 1:numel(groups)
    items = groups{g};
    for i = 1:numel(items)
        ids = [ids, string(items{i}.requirements(:))']; %#ok<AGROW>
    end
end
ids = unique(ids);
end
