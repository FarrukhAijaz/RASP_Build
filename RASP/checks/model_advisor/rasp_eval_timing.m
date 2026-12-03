function findings = rasp_eval_timing(ctx, checkId)
%RASP_EVAL_TIMING Solver and sample time checks.
modelName = ctx.modelName;
baseStep = ctx.spec.baseStepSeconds;
switch checkId
    case 'rasp.timing.fixed_step_discrete'
        problems = strings(1, 0);
        solverType = string(get_param(modelName, 'SolverType'));
        solver = string(get_param(modelName, 'Solver'));
        fixedStep = str2double(string(get_param(modelName, 'FixedStep')));
        continuousAllowed = string(get_param(modelName, 'SupportContinuousTime'));
        if solverType ~= "Fixed-step" || solver ~= "FixedStepDiscrete"
            problems(end + 1) = sprintf('Solver is %s (%s), expected a fixed-step discrete solver.', solver, solverType);
        end
        if abs(fixedStep - baseStep) > 1e-9
            problems(end + 1) = sprintf('Fixed step is %g s, expected the base step %g s.', fixedStep, baseStep);
        end
        if continuousAllowed ~= "off"
            problems(end + 1) = "Continuous time is enabled; it must be off for production code.";
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('Fixed-step discrete solver with a %g s base step and continuous time off.', baseStep), ...
            'Set the solver in the model configuration to Fixed-step / discrete with the base step from the specification.');
    case 'rasp.timing.sample_times_consistent'
        problems = strings(1, 0);
        for row = ctx.compiled(:)'
            times = row.sampleTimes;
            if isempty(times), continue; end
            for k = 1:size(times, 1)
                period = times(k, 1);
                if isinf(period), continue; end % constants
                if period <= 0 || abs(period / baseStep - round(period / baseStep)) > 1e-9
                    problems(end + 1) = sprintf('%s has sample time %g s, not a multiple of %g s.', row.path, period, baseStep); %#ok<AGROW>
                end
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('Every block runs at the %g s base rate or is constant.', baseStep), ...
            'Remove continuous or inherited sample times, or make them integer multiples of the base step.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
