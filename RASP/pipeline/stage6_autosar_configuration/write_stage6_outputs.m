function artifacts = write_stage6_outputs(repoRoot, ctx)
%WRITE_STAGE6_OUTPUTS Write the AUTOSAR configuration manifest, mapping report and status JSON.
%   ctx fields: runId, generatedAt, spec, manifest, info, result, warnings, errors,
%   logFile, status.

artifactDir = fullfile(repoRoot, "artifacts", "stage6");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end
manifestJson = fullfile(artifactDir, "autosar_configuration_manifest.json");
statusJson = fullfile(artifactDir, "stage6_status.json");
reportMd = fullfile(reportDir, "stage6_autosar_mapping_report.md");

spec = ctx.spec;
info = ctx.info;
result = ctx.result;
modelRel = relativePath(repoRoot, info.modelFile);

arxmlRows = struct('file', {}, 'sha256', {}, 'bytes', {});
for name = info.arxmlFiles(:)'
    path = fullfile(info.arxmlFolder, name);
    listing = dir(path);
    arxmlRows(end + 1) = struct('file', relativePath(repoRoot, path), 'sha256', file_sha256(path), ...
        'bytes', listing.bytes); %#ok<AGROW>
end

manifest = struct('runId', char(ctx.runId), 'generatedAt', ctx.generatedAt, ...
    'specVersion', char(spec.specVersion), 'platform', char(spec.platform), ...
    'schemaVersion', result.schemaVersion, ...
    'sourceModel', char(ctx.manifest.modelFile), 'sourceModelSha256', char(ctx.manifest.modelFileSha256), ...
    'modelName', char(ctx.manifest.modelName), 'modelFile', modelRel, ...
    'modelFileSha256', file_sha256(info.modelFile), ...
    'component', struct('name', char(spec.component.name), 'type', char(spec.component.type)), ...
    'baseStepSeconds', result.baseStep, ...
    'ports', result.mappedPorts, 'runnables', result.mappedRunnables, ...
    'runnableSymbols', result.arxml.runnableSymbols, 'initEvents', result.arxml.initEvents, ...
    'timingEvents', result.arxml.timingEvents, 'interfaces', result.arxml.interfaces, ...
    'implementationTypes', {cellstr(result.arxml.implementationTypes(:))'}, ...
    'parameters', result.mappedParameters, 'arxmlFiles', arxmlRows, ...
    'assumptions', {cellstr(string(spec.assumptions(:)))'});
writeJson(manifestJson, manifest);

failedChecks = sum(~[result.checks.passed]);
metrics = struct('ports', numel(result.mappedPorts), 'interfaces', numel(result.arxml.interfaces), ...
    'runnables', numel(result.mappedRunnables), 'initEvents', numel(result.arxml.initEvents), ...
    'timingEvents', numel(result.arxml.timingEvents), ...
    'calibrationParameters', numel(result.mappedParameters), 'arxmlFiles', numel(arxmlRows), ...
    'requirementLinks', result.traceLinks, 'checks', numel(result.checks), 'failedChecks', failedChecks);

artifacts = {relativePath(repoRoot, manifestJson), relativePath(repoRoot, statusJson), ...
    relativePath(repoRoot, reportMd), modelRel};
artifacts = [artifacts, {arxmlRows.file}, {relativePath(repoRoot, ctx.logFile)}];
nextStage = 'MODEL_ADVISOR_CHECKS';
if ctx.status == "FAILED", nextStage = ''; end
status = struct('runId', char(ctx.runId), 'stage', 'AUTOSAR_CONFIGURATION', 'status', char(ctx.status), ...
    'errors', {cellstr(ctx.errors(:))'}, 'warnings', {cellstr(ctx.warnings(:))'}, ...
    'artifacts', {artifacts}, 'metrics', metrics, 'nextStage', nextStage);
writeJson(statusJson, status);

fid = fopen(reportMd, "w");
fprintf(fid, "# Stage 6 AUTOSAR Mapping Report\n\n");
fprintf(fid, "- Run: %s\n- Generated: %s\n- Status: **%s**\n", ctx.runId, ctx.generatedAt, ctx.status);
fprintf(fid, "- Platform: AUTOSAR %s, schema %s\n", spec.platform, result.schemaVersion);
fprintf(fid, "- Source model: `%s` (unchanged)\n- AUTOSAR model: `%s`\n", ctx.manifest.modelFile, modelRel);
fprintf(fid, "- Component: `%s` (%s), base step %g s\n\n", spec.component.name, spec.component.type, result.baseStep);

fprintf(fid, "## Ports\n\n| Signal | Direction | Port | Interface | Data element | Access |\n|---|---|---|---|---|---|\n");
for p = result.mappedPorts(:)'
    fprintf(fid, "| `%s` | %s | `%s` | `%s` | `%s` | %s |\n", p.signal, p.direction, p.port, p.interface, p.dataElement, p.access);
end
fprintf(fid, "\n## Runnables and Events\n\n| Runnable | Kind |\n|---|---|\n");
for r = result.mappedRunnables(:)'
    fprintf(fid, "| `%s` | %s |\n", r.name, r.kind);
end
fprintf(fid, "\n| Initialization event | Triggers |\n|---|---|\n");
for e = result.arxml.initEvents(:)'
    fprintf(fid, "| `%s` | `%s` |\n", e.name, e.runnable);
end
fprintf(fid, "\n| Timing event | Period (s) | Triggers |\n|---|---|---|\n");
for e = result.arxml.timingEvents(:)'
    fprintf(fid, "| `%s` | %g | `%s` |\n", e.name, e.period, e.runnable);
end
fprintf(fid, "\n## Calibration Parameters\n\n| Parameter | Storage class | Calibration access | Init value |\n|---|---|---|---|\n");
for p = result.mappedParameters(:)'
    fprintf(fid, "| `%s` | %s | %s | %g |\n", p.name, p.storage, p.calibrationAccess, p.initValue);
end
fprintf(fid, "\n## ARXML\n\n| File | SHA-256 |\n|---|---|\n");
for a = arxmlRows(:)'
    fprintf(fid, "| `%s` | `%s` |\n", a.file, a.sha256);
end
fprintf(fid, "\n## Checks\n\n| Check | Severity | Result | Detail |\n|---|---|---|---|\n");
for c = result.checks(:)'
    fprintf(fid, "| %s | %s | %s | %s |\n", c.name, c.severity, passText(c.passed), strrep(c.detail, "|", "\|"));
end
fprintf(fid, "\n## Assumptions\n\n");
for a = string(spec.assumptions(:))'
    fprintf(fid, "- %s\n", a);
end
fclose(fid);
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end

function rel = relativePath(root, path)
rel = char(strrep(string(path), string(root) + filesep, ""));
end

function t = passText(flag)
if flag, t = "PASS"; else, t = "FAIL"; end
end
