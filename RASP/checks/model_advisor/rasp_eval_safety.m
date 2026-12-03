function findings = rasp_eval_safety(ctx, checkId)
%RASP_EVAL_SAFETY Safety and project rule checks.
modelName = ctx.modelName;
switch checkId
    case 'rasp.safety.prohibited_constructs'
        prohibited = string(ctx.catalog.parameters.prohibitedBlockTypes(:))';
        unsafe = string(ctx.catalog.parameters.unsafeBlockTypes(:))';
        blocks = find_system(modelName, 'FollowLinks', 'on', 'LookUnderMasks', 'all', 'Type', 'Block');
        problems = strings(1, 0);
        warnings = strings(1, 0);
        for i = 1:numel(blocks)
            type = string(get_param(blocks{i}, 'BlockType'));
            if any(type == prohibited)
                problems(end + 1) = sprintf('%s is a %s block, which is prohibited in production models.', blocks{i}, type); %#ok<AGROW>
            elseif any(type == unsafe)
                warnings(end + 1) = sprintf('%s is a %s block; it hides data flow and should be reviewed.', blocks{i}, type); %#ok<AGROW>
            end
            if any(type == ["Sum", "Product", "Gain", "Abs", "UnaryMinus"]) && integerOutput(ctx, blocks{i}) ...
                    && string(safeParam(blocks{i}, 'SaturateOnIntegerOverflow')) == "off"
                warnings(end + 1) = sprintf('%s does not saturate on integer overflow.', blocks{i}); %#ok<AGROW>
            end
            if type == "UnitDelay" && strlength(strtrim(string(safeParam(blocks{i}, 'InitialCondition')))) == 0
                problems(end + 1) = sprintf('%s has no initial condition.', blocks{i}); %#ok<AGROW>
            end
        end
        if isempty(problems) && isempty(warnings)
            findings = rasp_finding("pass", sprintf('None of %d blocks is prohibited or unsafe, all delays have initial conditions and integer arithmetic saturates.', numel(blocks)));
        else
            findings = [arrayfun(@(p) rasp_finding("fail", p, "Remove the block or replace it with an approved construct."), problems), ...
                arrayfun(@(w) rasp_finding("warning", w, "Review the construct or enable saturation on integer overflow."), warnings)];
        end
    case 'rasp.safety.provenance'
        problems = strings(1, 0);
        for stage = ["stage4", "stage5", "stage6"]
            status = string(ctx.stageStatus.(stage));
            if status == "FAILED" || status == "MISSING"
                problems(end + 1) = upper(stage) + " status is " + status + "."; %#ok<AGROW>
            end
        end
        if ~ctx.manifestCurrent
            problems(end + 1) = "The Stage 4 model was generated from different requirements than the current requirements manifest.";
        end
        sourceModel = fullfile(ctx.repoRoot, char(ctx.s6.sourceModel));
        if ~isfile(sourceModel)
            problems(end + 1) = "The generated source model " + string(ctx.s6.sourceModel) + " is missing.";
        elseif ~strcmp(file_sha256(sourceModel), char(ctx.s6.sourceModelSha256)) || ~strcmp(char(ctx.s6.sourceModelSha256), char(ctx.manifest.modelFileSha256))
            problems(end + 1) = "The generated source model hash differs from the Stage 4 and Stage 6 manifests.";
        end
        findings = rasp_findings_from_problems(problems, ...
            'Requirements, Stage 4 model, Stage 5 links and Stage 6 AUTOSAR copy form an unbroken, hash-verified chain.', ...
            'Re-run the earlier stages in order so every artifact derives from the current requirements.');
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end

function tf = integerOutput(ctx, block)
row = ctx.compiled(string({ctx.compiled.path}) == string(block));
tf = isscalar(row) && ~isempty(row.outTypes) && startsWith(row.outTypes(1), ["int", "uint"]);
end

function value = safeParam(block, name)
try
    value = get_param(block, name);
catch
    value = '';
end
end
