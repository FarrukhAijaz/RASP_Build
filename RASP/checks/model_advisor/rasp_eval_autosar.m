function findings = rasp_eval_autosar(ctx, checkId)
%RASP_EVAL_AUTOSAR AUTOSAR Classic compliance checks.
modelName = ctx.modelName;
spec = ctx.spec;
switch checkId
    case 'rasp.autosar.target_and_schema'
        target = string(get_param(modelName, 'SystemTargetFile'));
        schema = string(get_param(modelName, 'AutosarSchemaVersion'));
        problems = strings(1, 0);
        if target ~= "autosar.tlc"
            problems(end + 1) = "System target file is " + target + ", expected autosar.tlc.";
        end
        if schema ~= string(spec.schemaVersion)
            problems(end + 1) = "AUTOSAR schema version is " + schema + ", expected " + string(spec.schemaVersion) + ".";
        end
        if ctx.arxml.schemaLocation == ""
            problems(end + 1) = "The generated ARXML has no schema location.";
        end
        findings = rasp_findings_from_problems(problems, ...
            "Target autosar.tlc, schema " + string(spec.schemaVersion) + " and a matching ARXML schema location.", ...
            'Re-run Stage 6 to reconfigure the AUTOSAR model.');
    case 'rasp.autosar.ports_runnables_match_spec'
        slMap = autosar.api.getSimulinkMapping(modelName);
        arxml = ctx.arxml;
        problems = strings(1, 0);
        for p = spec.inports(:)'
            [port, element, access] = safeGet(@() getInport(slMap, char(p.signal)), 3);
            problems = [problems, portProblems(p, port, element, access, string(spec.dataAccess.inports), arxml.receiverPorts, arxml.interfaces)]; %#ok<AGROW>
        end
        for p = spec.outports(:)'
            [port, element, access] = safeGet(@() getOutport(slMap, char(p.signal)), 3);
            problems = [problems, portProblems(p, port, element, access, string(spec.dataAccess.outports), arxml.senderPorts, arxml.interfaces)]; %#ok<AGROW>
        end
        for kind = ["initialize", "periodic"]
            simulinkName = "Initialize";
            if kind == "periodic", simulinkName = "Periodic"; end
            expected = string(spec.runnables.(kind));
            actual = safeGet(@() getFunction(slMap, char(simulinkName)), 1);
            if actual ~= expected
                problems(end + 1) = sprintf('%s runnable is "%s", expected "%s".', kind, actual, expected); %#ok<AGROW>
            end
            if ~any(arxml.runnables == expected)
                problems(end + 1) = "Runnable " + expected + " is missing from the ARXML."; %#ok<AGROW>
            end
        end
        ev = arxml.timingEvents(string({arxml.timingEvents.name}) == string(spec.timingEvent.name));
        if ~isscalar(ev) || abs(ev.period - spec.timingEvent.periodSeconds) > 1e-9
            problems(end + 1) = "Timing event " + string(spec.timingEvent.name) + " is missing or has a different period.";
        end
        missingTypes = setdiff(unique(string([{spec.inports.dataType}, {spec.outports.dataType}])), arxml.implementationTypes);
        if ~isempty(missingTypes)
            problems(end + 1) = "ARXML lacks implementation data types: " + strjoin(missingTypes, ", ") + ".";
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d inports, %d outports, both runnables and the %g s timing event match the AUTOSAR specification.', ...
            numel(spec.inports), numel(spec.outports), spec.timingEvent.periodSeconds), ...
            'Re-run Stage 6 so the AUTOSAR mapping follows autosar/mappings/autosar_spec.json.');
    case 'rasp.autosar.arxml_current'
        problems = strings(1, 0);
        for f = ctx.s6.arxmlFiles(:)'
            file = fullfile(ctx.repoRoot, char(f.file));
            if ~isfile(file)
                problems(end + 1) = "ARXML file " + string(f.file) + " is missing."; %#ok<AGROW>
            elseif ~strcmp(file_sha256(file), char(f.sha256))
                problems(end + 1) = "ARXML file " + string(f.file) + " differs from the Stage 6 manifest."; %#ok<AGROW>
            end
        end
        if ~strcmp(file_sha256(ctx.modelFile), char(ctx.s6.modelFileSha256))
            problems(end + 1) = "The AUTOSAR model file differs from the Stage 6 manifest.";
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d ARXML files and the model file match the Stage 6 manifest hashes.', numel(ctx.s6.arxmlFiles)), ...
            'Re-run Stage 6 to regenerate the ARXML for the current model.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end

function varargout = safeGet(getter, count)
% Mapping getters throw when nothing is mapped; report that as "<unmapped>".
varargout = cell(1, count);
try
    [varargout{:}] = getter();
catch
    [varargout{:}] = deal("<unmapped>");
end
varargout = cellfun(@string, varargout, 'UniformOutput', false);
end

function problems = portProblems(p, port, element, access, expectedAccess, arxmlPorts, interfaces)
problems = strings(1, 0);
if port ~= string(p.port) || element ~= string(p.dataElement) || access ~= expectedAccess
    problems(end + 1) = sprintf('%s is mapped to %s/%s/%s, expected %s/%s/%s.', p.signal, port, element, access, ...
        p.port, p.dataElement, expectedAccess);
end
if ~any(arxmlPorts == string(p.port))
    problems(end + 1) = "Port " + string(p.port) + " is missing from the ARXML.";
end
iface = interfaces(string({interfaces.name}) == string(p.interface));
if ~isscalar(iface) || ~any(iface.dataElements == string(p.dataElement))
    problems(end + 1) = sprintf('Interface %s with data element %s is missing from the ARXML.', p.interface, p.dataElement);
end
end
