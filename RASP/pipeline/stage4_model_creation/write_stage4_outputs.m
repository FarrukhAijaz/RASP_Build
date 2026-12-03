function artifacts = write_stage4_outputs(repoRoot, ctx)
%WRITE_STAGE4_OUTPUTS Write the Stage 4 manifest, reports and status contract.
%   ctx fields: runId, spec, elements, checks, findings, modelFolder,
%   modelFile, sourceHash, previousManifest, activeIds, warnings, errors,
%   logFile, generatedAt.

artifactDir = fullfile(repoRoot, "artifacts", "stage4");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), reportDir = char(reportDir); mkdir(reportDir); end

manifestPath = fullfile(artifactDir, "model_generation_manifest.json");
statusPath = fullfile(artifactDir, "stage4_status.json");
changePath = fullfile(reportDir, "stage4_model_change_report.md");
structurePath = fullfile(reportDir, "stage4_model_structure_report.md");

elements = ctx.elements;
passed = all([ctx.checks.passed]) && isempty(ctx.errors);
status = "PASSED";
if ~passed
    status = "FAILED";
elseif ~isempty(ctx.warnings)
    status = "WARNING";
end

% --- change set against the previous manifest ---
current = elementKeys(elements);
if isempty(ctx.previousManifest)
    previous = containers.Map('KeyType', 'char', 'ValueType', 'char');
else
    previous = elementKeys(ctx.previousManifest.elements);
end
currentKeys = string(keys(current));
previousKeys = string(keys(previous));
added = setdiff(currentKeys, previousKeys);
removed = setdiff(previousKeys, currentKeys);
common = intersect(currentKeys, previousKeys);
modified = strings(0);
for k = common
    if ~strcmp(current(char(k)), previous(char(k)))
        modified(end + 1) = k; %#ok<AGROW>
    end
end
unchanged = setdiff(common, modified);

% --- manifest ---
reqMap = struct();
for i = 1:numel(ctx.activeIds)
    reqMap.(matlab.lang.makeValidName(ctx.activeIds{i})) = struct('id', ctx.activeIds{i}, 'elements', {{}});
end
manifest = struct( ...
    'runId', ctx.runId, ...
    'generatedAt', ctx.generatedAt, ...
    'specVersion', ctx.spec.specVersion, ...
    'templateVersion', ctx.spec.templateVersion, ...
    'requirementsSourceHash', ctx.sourceHash, ...
    'modelName', ctx.spec.modelName, ...
    'modelFolder', relativePath(repoRoot, ctx.modelFolder), ...
    'modelFile', relativePath(repoRoot, ctx.modelFile), ...
    'dataDictionary', ctx.spec.dataDictionary, ...
    'pathNote', 'The model folder must be on the MATLAB path (addpath) before loading, because the data dictionary is resolved through the path.', ...
    'modelFileSha256', fileSha256(ctx.modelFile), ...
    'elements', elements, ...
    'requirementCoverage', {requirementCoverage(ctx.activeIds, elements)});
writeJson(manifestPath, manifest);

% --- status contract (Section 9) ---
metrics = struct( ...
    'requirements', numel(ctx.activeIds), ...
    'requirementsCovered', sum(arrayfun(@(c) c.elementCount > 0, [manifest.requirementCoverage{:}])), ...
    'modelElements', numel(elements), ...
    'elementsAdded', numel(added), ...
    'elementsModified', numel(modified), ...
    'elementsRemoved', numel(removed), ...
    'checksPassed', sum([ctx.checks.passed]), ...
    'checksTotal', numel(ctx.checks));
nextStage = "TEST_CREATION";
if ~passed, nextStage = ""; end
artifacts = {relativePath(repoRoot, manifestPath), relativePath(repoRoot, changePath), ...
    relativePath(repoRoot, structurePath), relativePath(repoRoot, statusPath), ...
    relativePath(repoRoot, ctx.modelFile), relativePath(repoRoot, ctx.logFile)};
statusDoc = struct( ...
    'runId', ctx.runId, ...
    'stage', 'MODEL_CREATION', ...
    'status', char(status), ...
    'errors', {cellstr(ctx.errors(:))'}, ...
    'warnings', {cellstr(ctx.warnings(:))'}, ...
    'artifacts', {artifacts}, ...
    'metrics', metrics, ...
    'nextStage', char(nextStage));
writeJson(statusPath, statusDoc);

% --- change report ---
fid = fopen(changePath, "w");
fprintf(fid, "# Stage 4 Model Change Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Model: `%s`\n- Spec version: %s (template %s)\n", ...
    ctx.runId, ctx.generatedAt, manifest.modelFile, ctx.spec.specVersion, ctx.spec.templateVersion);
fprintf(fid, "- Requirements source hash: `%s`\n", ctx.sourceHash);
if isempty(ctx.previousManifest)
    fprintf(fid, "- Previous manifest: none (initial model creation)\n\n");
else
    fprintf(fid, "- Previous manifest run: %s\n\n", ctx.previousManifest.runId);
end
fprintf(fid, "## Summary\n\n| Change | Count |\n|---|---|\n");
fprintf(fid, "| Added | %d |\n| Modified | %d |\n| Removed | %d |\n| Unchanged | %d |\n\n", ...
    numel(added), numel(modified), numel(removed), numel(unchanged));
writeChangeSection(fid, "Added elements", added, current);
writeChangeSection(fid, "Modified elements", modified, current);
writeChangeSection(fid, "Removed elements", removed, previous);
fclose(fid);

% --- structure report ---
fid = fopen(structurePath, "w");
fprintf(fid, "# Stage 4 Model Structure Report\n\n");
fprintf(fid, "- Model: `%s`\n- Data dictionary: `%s`\n- Base sample time: %g s\n\n", ...
    manifest.modelFile, ctx.spec.dataDictionary, ctx.spec.baseSampleTime);
fprintf(fid, "## Interface\n\n| Direction | Signal | Data type | Requirements |\n|---|---|---|---|\n");
ins = num2cell(ctx.spec.interface.inputs);
for i = 1:numel(ins)
    fprintf(fid, "| input | `%s` | %s | %s |\n", ins{i}.name, ins{i}.dataType, strjoin(string(ins{i}.requirements), ", "));
end
outs = num2cell(ctx.spec.interface.outputs);
for i = 1:numel(outs)
    fprintf(fid, "| output | `%s` | %s | %s |\n", outs{i}.name, outs{i}.dataType, strjoin(string(outs{i}.requirements), ", "));
end
fprintf(fid, "\n## Parameters (data dictionary)\n\n| Name | Type | Value | Requirements |\n|---|---|---|---|\n");
params = num2cell(ctx.spec.parameters);
for i = 1:numel(params)
    fprintf(fid, "| `%s` | %s | %g | %s |\n", params{i}.name, params{i}.dataType, params{i}.value, ...
        strjoin(string(params{i}.requirements), ", "));
end
fprintf(fid, "\n## Components\n\n| Component | Kind | Output | Requirements | Description |\n|---|---|---|---|---|\n");
comps = spec_components(ctx.spec);
for i = 1:numel(comps)
    fprintf(fid, "| %s | %s | `%s` | %s | %s |\n", comps{i}.id, comps{i}.kind, comps{i}.output, ...
        strjoin(string(comps{i}.requirements), ", "), comps{i}.description);
end
fprintf(fid, "\n## Requirement Coverage\n\n| Requirement | Mapped elements |\n|---|---|\n");
coverage = [manifest.requirementCoverage{:}];
for i = 1:numel(coverage)
    fprintf(fid, "| %s | %d |\n", coverage(i).id, coverage(i).elementCount);
end
fprintf(fid, "\n## Exit-Criteria Checks\n\n| Check | Result | Detail |\n|---|---|---|\n");
for i = 1:numel(ctx.checks)
    fprintf(fid, "| %s | %s | %s |\n", ctx.checks(i).name, passText(ctx.checks(i).passed), ctx.checks(i).detail);
end
fprintf(fid, "\n## Modelling Assumptions (confirm with requirement owner)\n\n");
for a = string(ctx.spec.assumptions(:))'
    fprintf(fid, "- %s\n", a);
end
if ~isempty(ctx.warnings)
    fprintf(fid, "\n## Warnings\n\n");
    for w = ctx.warnings(:)'
        fprintf(fid, "- %s\n", w);
    end
end
fprintf(fid, "\n## Overall Status: %s\n", status);
fclose(fid);
end

function keysMap = elementKeys(elements)
keysMap = containers.Map('KeyType', 'char', 'ValueType', 'char');
for i = 1:numel(elements)
    keysMap(char(string(elements(i).kind) + "|" + string(elements(i).path))) = ...
        char(strjoin(sort(string(elements(i).requirements(:))'), ","));
end
end

function writeChangeSection(fid, titleText, keysList, lookup)
fprintf(fid, "## %s\n\n", titleText);
if isempty(keysList)
    fprintf(fid, "None.\n\n");
    return
end
fprintf(fid, "| Element | Requirements |\n|---|---|\n");
for k = keysList(:)'
    fprintf(fid, "| `%s` | %s |\n", strrep(k, "|", "\|"), strrep(lookup(char(k)), ",", ", "));
end
fprintf(fid, "\n");
end

function coverage = requirementCoverage(activeIds, elements)
coverage = cell(1, numel(activeIds));
for i = 1:numel(activeIds)
    paths = strings(0);
    for j = 1:numel(elements)
        if any(string(elements(j).requirements) == string(activeIds{i}))
            paths(end + 1) = string(elements(j).path); %#ok<AGROW>
        end
    end
    coverage{i} = struct('id', activeIds{i}, 'elementCount', numel(paths), 'elements', {cellstr(paths(:))'});
end
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end

function text = passText(flag)
if flag, text = "PASS"; else, text = "FAIL"; end
end

function h = fileSha256(path)
md = java.security.MessageDigest.getInstance('SHA-256');
fid = fopen(path, 'r');
bytes = fread(fid, inf, '*uint8');
fclose(fid);
md.update(bytes);
h = lower(sprintf('%02x', typecast(md.digest(), 'uint8')));
end
