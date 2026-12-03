function ports = read_model_ports(modelFile, repoRoot, spec)
%READ_MODEL_PORTS Return the root Inport/Outport blocks of a model without saving it.
%   Fields: name, direction, port, dataType. A port whose OutDataTypeStr is
%   'Inherit: ...' takes the data type from the AUTOSAR spec.

[modelFolder, modelName] = fileparts(modelFile);
addpath(char(modelFolder), char(fullfile(repoRoot, "requirements")));
pathCleanup = onCleanup(@() rmpath(char(modelFolder), char(fullfile(repoRoot, "requirements"))));
bdclose("all");
load_system(modelFile);
modelCleanup = onCleanup(@() bdclose(modelName));

ports = struct('name', {}, 'direction', {}, 'port', {}, 'dataType', {});
for direction = ["Inport", "Outport"]
    blocks = find_system(modelName, "SearchDepth", 1, "BlockType", direction);
    specPool = spec.inports;
    if direction == "Outport", specPool = spec.outports; end
    for b = blocks(:)'
        name = string(get_param(b{1}, "Name"));
        dtype = string(get_param(b{1}, "OutDataTypeStr"));
        if startsWith(dtype, "Inherit")
            hit = specPool(string({specPool.signal}) == name);
            dtype = "";
            if ~isempty(hit), dtype = string(hit.dataType); end
        end
        ports(end + 1) = struct('name', name, 'direction', direction, ...
            'port', str2double(get_param(b{1}, "Port")), 'dataType', dtype); %#ok<AGROW>
    end
end
end
