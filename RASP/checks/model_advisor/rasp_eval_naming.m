function findings = rasp_eval_naming(ctx, checkId)
%RASP_EVAL_NAMING Naming convention checks (pipeline_config.json namingConventions).
modelName = ctx.modelName;
params = ctx.catalog.parameters;
switch checkId
    case 'rasp.naming.signal_prefixes'
        prefixes = string(params.signalPrefixes(:))';
        names = [string({ctx.spec.inports.signal}), string({ctx.spec.outports.signal}), string({ctx.spec.calibrationParameters.name})];
        rootPorts = [getRootNames(modelName, 'Inport'), getRootNames(modelName, 'Outport')];
        problems = strings(1, 0);
        for n = unique([names, rootPorts])
            if ~any(startsWith(n, prefixes))
                problems(end + 1) = n + " does not start with an upstream prefix (" + strjoin(prefixes, ", ") + "); signal names must not be renamed."; %#ok<AGROW>
            end
        end
        for n = rootPorts
            if ~any(names == n)
                problems(end + 1) = "Root port " + n + " is not an interface signal of the specification."; %#ok<AGROW>
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('All %d interface and calibration names keep the upstream prefixes %s.', numel(unique([names, rootPorts])), strjoin(prefixes, ", ")), ...
            'Rename the element to the exact upstream name from the requirements.');
    case 'rasp.naming.identifiers'
        pattern = string(params.identifierPattern);
        subsystems = find_system(modelName, 'LookUnderMasks', 'all', 'BlockType', 'SubSystem');
        candidates = [getRootNames(modelName, 'Inport'), getRootNames(modelName, 'Outport'), ...
            string(get_param(subsystems, 'Name'))'];
        [chartNames, stateNames] = stateflowNames(modelName);
        candidates = unique([candidates, chartNames, stateNames]);
        bad = candidates(cellfun(@isempty, regexp(candidates, pattern, 'once')));
        problems = "Name """ + bad + """ is not a valid identifier for code generation (pattern " + pattern + ").";
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d port, subsystem, chart and state names are valid identifiers.', numel(candidates)), ...
            'Use letters, digits and underscores, starting with a letter.');
    case 'rasp.naming.project_names'
        pattern = string(params.projectFilePattern);
        [modelFolder, name, ext] = fileparts(ctx.modelFile);
        [~, folderName] = fileparts(modelFolder);
        [~, arxmlBase, arxmlExt] = fileparts(string({ctx.s6.arxmlFiles.file}));
        items = unique([string(name) + string(ext), string(folderName), string(ctx.manifest.dataDictionary), ...
            arxmlBase + arxmlExt]);
        bad = items(cellfun(@isempty, regexp(items, pattern, 'once')));
        problems = "File or folder name """ + bad + """ is not snake_case (pattern " + pattern + ").";
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d project, model and ARXML file names follow the snake_case convention.', numel(items)), ...
            'Rename the file using lowercase letters, digits, underscores and dots.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end

function names = getRootNames(modelName, blockType)
blocks = find_system(modelName, 'SearchDepth', 1, 'BlockType', blockType);
names = string(get_param(blocks, 'Name'))';
end

function [chartNames, stateNames] = stateflowNames(modelName)
chartNames = strings(1, 0);
stateNames = strings(1, 0);
for c = rasp_stateflow_charts(modelName)'
    chartNames(end + 1) = string(c.Name); %#ok<AGROW>
    for s = c.find('-isa', 'Stateflow.State')'
        stateNames(end + 1) = string(s.Name); %#ok<AGROW>
    end
end
end
