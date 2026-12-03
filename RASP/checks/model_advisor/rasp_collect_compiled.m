function rows = rasp_collect_compiled(modelName)
%RASP_COLLECT_COMPILED Compiled data types, widths and sample times of every block.
%   Compiles the model once so the evaluators can read the results without
%   compiling inside Model Advisor callbacks. The model is terminated afterwards.
rows = struct('path', {}, 'blockType', {}, 'outTypes', {}, 'inTypes', {}, 'outWidths', {}, 'sampleTimes', {});
feval(modelName, [], [], [], 'compile');
termCleanup = onCleanup(@() feval(modelName, [], [], [], 'term'));
blocks = find_system(modelName, 'FollowLinks', 'on', 'LookUnderMasks', 'all', 'Type', 'Block');
for i = 1:numel(blocks)
    handles = get_param(blocks{i}, 'PortHandles');
    outTypes = strings(1, 0);
    outWidths = zeros(1, 0);
    for h = handles.Outport(:)'
        outTypes(end + 1) = string(get_param(h, 'CompiledPortDataType')); %#ok<AGROW>
        outWidths(end + 1) = prod(get_param(h, 'CompiledPortDimensions')); %#ok<AGROW>
    end
    inTypes = strings(1, 0);
    for h = handles.Inport(:)'
        inTypes(end + 1) = string(get_param(h, 'CompiledPortDataType')); %#ok<AGROW>
    end
    sampleTimes = get_param(blocks{i}, 'CompiledSampleTime');
    if iscell(sampleTimes)
        sampleTimes = vertcat(sampleTimes{:});
    end
    rows(end + 1) = struct('path', string(blocks{i}), 'blockType', string(get_param(blocks{i}, 'BlockType')), ...
        'outTypes', outTypes, 'inTypes', inTypes, 'outWidths', outWidths, 'sampleTimes', sampleTimes); %#ok<AGROW>
end
end
