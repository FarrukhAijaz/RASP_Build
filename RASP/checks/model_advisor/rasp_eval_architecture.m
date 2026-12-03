function findings = rasp_eval_architecture(ctx, checkId)
%RASP_EVAL_ARCHITECTURE Model architecture checks.
modelName = ctx.modelName;
switch checkId
    case 'rasp.arch.structure_matches_manifest'
        problems = strings(1, 0);
        blockKinds = ["component", "block", "interface_input", "interface_output"];
        known = strings(1, 0);
        for e = ctx.manifest.elements(:)'
            if isempty(e.sid) || string(e.kind) == "parameter", continue; end
            try
                handle = Simulink.ID.getHandle(char(e.sid));
            catch
                problems(end + 1) = "Element " + string(e.path) + " (" + string(e.sid) + ") no longer exists."; %#ok<AGROW>
                continue;
            end
            if any(string(e.kind) == blockKinds)
                actual = string(getfullname(handle));
                known(end + 1) = actual; %#ok<AGROW>
                if actual ~= string(e.path)
                    problems(end + 1) = "Element " + string(e.sid) + " moved from " + string(e.path) + " to " + actual + "."; %#ok<AGROW>
                end
            end
        end
        blocks = string(find_system(modelName, 'LookUnderMasks', 'all', 'Type', 'Block'));
        blocks = blocks(blocks ~= string(modelName));
        extra = setdiff(blocks(:)', known);
        extra = extra(~startsWith(extra, known + "/")); % content of a Stateflow chart is not a block
        for b = extra
            problems(end + 1) = "Block " + b + " is not in the generation manifest."; %#ok<AGROW>
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('All manifest elements resolve by SID and the model holds %d blocks, all known to the manifest.', numel(blocks)), ...
            'Regenerate the model with Stage 4 instead of editing it by hand.');
    case 'rasp.arch.connectivity'
        problems = strings(1, 0);
        blocks = find_system(modelName, 'FollowLinks', 'on', 'LookUnderMasks', 'all', 'Type', 'Block');
        for i = 1:numel(blocks)
            handles = get_param(blocks{i}, 'PortHandles');
            for kind = ["Inport", "Outport"]
                for p = 1:numel(handles.(kind))
                    if get_param(handles.(kind)(p), 'Line') == -1
                        problems(end + 1) = sprintf('%s port %d of %s is not connected.', kind, p, blocks{i}); %#ok<AGROW>
                    end
                end
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('All ports of %d blocks are connected.', numel(blocks)), 'Connect or remove the unconnected port.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
