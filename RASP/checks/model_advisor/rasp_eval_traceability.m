function findings = rasp_eval_traceability(ctx, checkId)
%RASP_EVAL_TRACEABILITY Requirements traceability checks.
switch checkId
    case 'rasp.trace.links_complete'
        result = validate_traceability(ctx.modelFile, ctx.manifest.elements, ctx.reqSetPath, ctx.requirements, ...
            strings(1, 0), containers.Map('KeyType', 'char', 'ValueType', 'any'), false, ctx.manifestCurrent);
        failed = result.checks(~[result.checks.passed] & string({result.checks.severity}) == "error");
        problems = string({failed.name}) + ": " + string({failed.detail});
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d requirement links validate against the Stage 4 manifest and the current requirements.', numel(result.links)), ...
            'Re-run Stage 5 to synchronise the links, or regenerate the model when the requirements changed.');
    case 'rasp.trace.requirement_coverage'
        elements = ctx.manifest.elements;
        covered = strings(1, 0);
        for i = 1:numel(elements)
            covered = [covered, string(elements(i).requirements(:))']; %#ok<AGROW>
        end
        activeIds = string({ctx.requirements.RequirementID});
        problems = strings(1, 0);
        for id = activeIds
            if ~any(covered == id)
                problems(end + 1) = "Active requirement " + id + " is not implemented by any model element."; %#ok<AGROW>
            end
        end
        for id = setdiff(unique(covered), activeIds)
            problems(end + 1) = "The model references " + id + ", which is not an active requirement."; %#ok<AGROW>
        end
        if ~ctx.manifestCurrent
            problems(end + 1) = "The Stage 4 manifest was generated from a different requirements source hash.";
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('All %d active requirements are implemented and the manifest matches the requirements source hash.', numel(activeIds)), ...
            'Regenerate the model (Stage 4) for the current requirement set.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
