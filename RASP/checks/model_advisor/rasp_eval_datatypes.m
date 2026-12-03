function findings = rasp_eval_datatypes(ctx, checkId)
%RASP_EVAL_DATATYPES Interface, parameter and signal data type checks.
modelName = ctx.modelName;
switch checkId
    case 'rasp.types.interface_and_parameter_types'
        problems = strings(1, 0);
        compiled = ctx.compiled;
        for p = ctx.spec.inports(:)'
            row = compiled(string({compiled.path}) == modelName + "/" + string(p.signal));
            actual = ternary(isscalar(row) && ~isempty(row.outTypes), row.outTypes(1), "<missing>");
            if actual ~= string(p.dataType)
                problems(end + 1) = sprintf('Inport %s has type %s, expected %s.', p.signal, actual, p.dataType); %#ok<AGROW>
            end
        end
        for p = ctx.spec.outports(:)'
            row = compiled(string({compiled.path}) == modelName + "/" + string(p.signal));
            actual = ternary(isscalar(row) && ~isempty(row.inTypes), row.inTypes(1), "<missing>");
            if actual ~= string(p.dataType)
                problems(end + 1) = sprintf('Outport %s has type %s, expected %s.', p.signal, actual, p.dataType); %#ok<AGROW>
            end
        end
        dd = Simulink.data.dictionary.open(fullfile(fileparts(ctx.modelFile), char(ctx.manifest.dataDictionary)));
        ddCleanup = onCleanup(@() close(dd));
        section = getSection(dd, 'Design Data');
        for p = ctx.spec.calibrationParameters(:)'
            try
                value = getValue(getEntry(section, char(p.name)));
                actual = string(value.DataType);
            catch
                actual = "<missing>";
            end
            if actual ~= string(p.dataType)
                problems(end + 1) = sprintf('Parameter %s has type %s, expected %s.', p.name, actual, p.dataType); %#ok<AGROW>
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d ports and %d calibration parameters have the specified data types.', ...
            numel(ctx.spec.inports) + numel(ctx.spec.outports), numel(ctx.spec.calibrationParameters)), ...
            'Correct the data type in the model or in autosar_spec.json and re-run Stages 4 and 6.');
    case 'rasp.types.no_floating_point'
        prohibited = string(ctx.catalog.parameters.prohibitedDataTypes(:))';
        problems = strings(1, 0);
        for row = ctx.compiled(:)'
            used = intersect([row.outTypes, row.inTypes], prohibited);
            if ~isempty(used)
                problems(end + 1) = sprintf('%s uses %s.', row.path, strjoin(used, ", ")); %#ok<AGROW>
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('No signal of %d blocks uses %s.', numel(ctx.compiled), strjoin(prohibited, " or ")), ...
            'Use a fixed-point or integer type. Floating-point types are not allowed for this component.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end

function out = ternary(condition, a, b)
if condition, out = a; else, out = b; end
end
