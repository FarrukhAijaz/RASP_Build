function findings = rasp_eval_stateflow(ctx, checkId)
%RASP_EVAL_STATEFLOW Stateflow chart rules.
modelName = ctx.modelName;
charts = rasp_stateflow_charts(modelName);
switch checkId
    case 'rasp.stateflow.chart_completeness'
        problems = strings(1, 0);
        for chart = charts'
            label = string(chart.Path);
            transitions = chart.find('-isa', 'Stateflow.Transition');
            states = chart.find('-isa', 'Stateflow.State');
            isDefault = arrayfun(@(t) isempty(t.Source), transitions);
            if ~any(isDefault)
                problems(end + 1) = label + " has no default transition."; %#ok<AGROW>
            end
            for t = transitions(~isDefault)'
                if isempty(t.Destination)
                    problems(end + 1) = label + ": a transition from " + string(t.Source.Name) + " has no destination."; %#ok<AGROW>
                end
                if strlength(strtrim(string(t.LabelString))) == 0
                    problems(end + 1) = label + ": the transition from " + string(t.Source.Name) + " has no condition or event."; %#ok<AGROW>
                end
            end
            for s = states'
                if isempty(s.sinkedTransitions)
                    problems(end + 1) = label + ": state " + string(s.Name) + " is unreachable."; %#ok<AGROW>
                end
                if isempty(s.sourcedTransitions)
                    problems(end + 1) = label + ": state " + string(s.Name) + " has no exit transition (dead end)."; %#ok<AGROW>
                end
            end
        end
        if isempty(charts)
            problems = "The model contains no Stateflow chart.";
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('%d chart(s): each has a default transition, labelled transitions, and reachable states with exits.', numel(charts)), ...
            'Complete the chart so that every state is reachable and every transition is labelled.', "fail");
    case 'rasp.stateflow.requirement_ids'
        active = string({ctx.requirements.RequirementID});
        problems = strings(1, 0);
        known = strings(1, 0);
        for e = ctx.manifest.elements(:)'
            kind = string(e.kind);
            if kind ~= "state" && kind ~= "transition", continue; end
            known(end + 1) = string(e.sid); %#ok<AGROW>
            ids = string(e.requirements(:))';
            if isempty(ids)
                problems(end + 1) = kind + " " + string(e.path) + " has no requirement ID."; %#ok<AGROW>
            elseif any(~ismember(ids, active))
                problems(end + 1) = kind + " " + string(e.path) + " cites an inactive requirement."; %#ok<AGROW>
            end
        end
        for chart = charts'
            objects = [chart.find('-isa', 'Stateflow.State'); chart.find('-isa', 'Stateflow.Transition')];
            for o = objects'
                if isa(o, 'Stateflow.Transition') && isempty(o.Source), continue; end % default transition
                sid = string(Simulink.ID.getSID(o));
                if ~any(known == sid)
                    problems(end + 1) = "Chart element " + sid + " is not in the generation manifest, so it has no requirement ID."; %#ok<AGROW>
                end
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('All %d chart states and transitions carry active requirement IDs.', numel(known)), ...
            'Add the requirement ID to the element through Stage 4 and re-run Stage 5.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
