function findings = rasp_eval_codegen(ctx, checkId)
%RASP_EVAL_CODEGEN Code generation compatibility checks.
modelName = ctx.modelName;
switch checkId
    case 'rasp.codegen.model_configuration'
        problems = strings(1, 0);
        expected = {'SystemTargetFile', 'autosar.tlc'; 'DefaultParameterBehavior', 'Inlined'; ...
            'SupportContinuousTime', 'off'; 'SolverType', 'Fixed-step'};
        for i = 1:size(expected, 1)
            actual = string(get_param(modelName, expected{i, 1}));
            if actual ~= string(expected{i, 2})
                problems(end + 1) = sprintf('%s is %s, expected %s.', expected{i, 1}, actual, expected{i, 2}); %#ok<AGROW>
            end
        end
        if string(get_param(modelName, 'ProdHWDeviceType')) == ""
            problems(end + 1) = "No production hardware device is configured.";
        end
        try
            validateText = strtrim(string(evalc('autosar.api.validateModel(modelName)')));
            if strlength(validateText) > 0 && contains(validateText, ["error", "Error"])
                problems(end + 1) = "autosar.api.validateModel reported: " + validateText;
            end
        catch err
            problems(end + 1) = "autosar.api.validateModel failed: " + string(err.message);
        end
        findings = rasp_findings_from_problems(problems, ...
            'Model configuration is complete for AUTOSAR code generation and autosar.api.validateModel reports no errors.', ...
            'Fix the model configuration through Stage 6.');
    case 'rasp.codegen.build_reproduces_arxml'
        build = ctx.build;
        if ~build.ok
            findings = rasp_finding("fail", "The ARXML build did not complete: " + build.message, ...
                'Check the code generation log; the model must build without errors.');
            return;
        end
        problems = strings(1, 0);
        for f = ctx.s6.arxmlFiles(:)'
            [~, base, ext] = fileparts(char(f.file));
            idx = find(build.files == string([base ext]));
            if isempty(idx)
                problems(end + 1) = "The build did not produce " + string([base ext]) + "."; %#ok<AGROW>
            elseif build.contentSha256(idx) ~= string(rasp_content_sha256(fullfile(ctx.repoRoot, char(f.file))))
                problems(end + 1) = string([base ext]) + " from a fresh build differs from the Stage 6 ARXML beyond the generation time and element UUIDs."; %#ok<AGROW>
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            sprintf('A fresh build reproduces all %d Stage 6 ARXML files (ignoring the generation time and element UUIDs).', numel(ctx.s6.arxmlFiles)), ...
            'Re-run Stage 6 so the committed ARXML matches the current model.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
