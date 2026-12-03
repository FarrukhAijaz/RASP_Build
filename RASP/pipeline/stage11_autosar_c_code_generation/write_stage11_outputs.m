function artifacts = write_stage11_outputs(repoRoot, out)
%WRITE_STAGE11_OUTPUTS Write the build log, static-analysis logs, code manifest, status and report.
%   out fields: runId, generatedAt, status, modelFile, modelFileSha256, specVersion, genDirRel, gen, analysis,
%   arxmlSummary, requirementIds, checks, findings, errors, warnings, assumptions, information, limitations, logFile, overrides.

artifactDir = fullfile(repoRoot, "artifacts", "stage11");
reportDir = fullfile(repoRoot, "reports");
if ~isfolder(artifactDir), mkdir(artifactDir); end
if ~isfolder(reportDir), mkdir(reportDir); end
statusJson = fullfile(artifactDir, "stage11_status.json");
reportMd = fullfile(reportDir, "stage11_code_generation_report.md");
failed = out.status == "FAILED";
hasCode = strlength(out.genDirRel) > 0 && isfolder(fullfile(repoRoot, char(out.genDirRel)));

artifacts = ["artifacts/stage11/stage11_status.json", "reports/stage11_code_generation_report.md", out.logFile];
metrics = struct('files', 0, 'cFiles', 0, 'headerFiles', 0, 'arxmlFiles', 0, 'sourceLines', 0, ...
    'gccWarnings', 0, 'staticAnalysisFindings', 0, 'requirementsTraced', 0, 'checks', numel(out.checks), ...
    'errors', numel(out.errors), 'warnings', numel(out.warnings), 'generationSeconds', out.gen.durationSeconds);

if hasCode
    genDir = fullfile(repoRoot, char(out.genDirRel));
    writeBuildLog(genDir, out);
    writeAnalysisLogs(genDir, out.analysis);
    files = listFiles(genDir);
    metrics.files = numel(files) + 1;
    metrics.cFiles = sum(startsWith(string({files.path}), "source/") & endsWith(string({files.path}), ".c"));
    metrics.headerFiles = sum(startsWith(string({files.path}), "include/"));
    metrics.arxmlFiles = sum(endsWith(string({files.path}), ".arxml"));
    for f = files(string({files.path}) == "source/" + out.gen.modelName + ".c")
        metrics.sourceLines = numel(splitlines(string(fileread(fullfile(genDir, f.path)))));
    end
    if ~isempty(out.analysis)
        metrics.gccWarnings = sum([out.analysis.compile.warnings]);
        metrics.staticAnalysisFindings = numel(out.analysis.tidy.findings);
    end
    metrics.requirementsTraced = numel(out.requirementIds) - sum(contains(string({out.findings.message}), "is not referenced"));

    manifest = struct('runId', out.runId, 'generatedAt', out.generatedAt, 'status', out.status, ...
        'model', struct('file', out.modelFile, 'sha256', out.modelFileSha256), 'autosarSpecVersion', out.specVersion, ...
        'settings', out.gen.settings, 'overriddenInMemory', overridesToStruct(out.overrides), ...
        'tools', toolInfo(out.analysis), 'externalIncludesUsedForCompile', cellstr(externalIncludes(out.analysis)), ...
        'metrics', metrics, 'checks', out.checks, 'files', files, ...
        'notes', "The manifest itself is not listed in files[].");
    writeJson(fullfile(genDir, "code_generation_manifest.json"), manifest);
    artifacts = [artifacts, out.genDirRel + "/code_generation_manifest.json"];
end

next = 'SOFTWARE_IN_THE_LOOP_TESTING';
if failed, next = ''; end
writeJson(statusJson, struct('runId', out.runId, 'stage', 'AUTOSAR_C_CODE_GENERATION', 'status', out.status, ...
    'errors', out.errors, 'warnings', out.warnings, 'information', {cellstr(out.information(:))'}, ...
    'limitations', {cellstr(out.limitations(:))'}, 'artifacts', artifacts, 'codePackage', out.genDirRel, ...
    'modelFile', out.modelFile, 'modelFileSha256', out.modelFileSha256, 'metrics', metrics, 'nextStage', next));
writeReport(reportMd, out, metrics, hasCode);
end

function writeBuildLog(genDir, out)
fid = fopen(fullfile(genDir, "build.log"), "w");
closer = onCleanup(@() fclose(fid));
fprintf(fid, "RASP Stage 11 build log — %s — %s\n", out.runId, out.generatedAt);
fprintf(fid, "Model: %s\n\n== autosar.api.validateModel ==\n%s\n", out.modelFile, out.gen.validateOutput);
fprintf(fid, "\n== slbuild (%s) ==\n%s\n", out.gen.modelName, out.gen.buildOutput);
if ~isempty(out.analysis)
    fprintf(fid, "\n== gcc (C99, strict warnings) ==\n");
    for c = out.analysis.compile(:)'
        fprintf(fid, "-- %s [%s] exit code %d, %d warning(s)\n%s\n", c.file, c.role, c.exitCode, c.warnings, c.output);
    end
end
end

function writeAnalysisLogs(genDir, analysis)
if isempty(analysis), return; end
dirPath = fullfile(genDir, "static_analysis");
mkdir(dirPath);
fid = fopen(fullfile(dirPath, "clang_tidy.log"), "w");
fprintf(fid, "%s\nchecks: clang-analyzer-*, bugprone-*, cert-*\nexit code: %s\n\n%s\n", ...
    analysis.tidy.version, string(analysis.tidy.exitCode), analysis.tidy.output);
fclose(fid);
end

function files = listFiles(genDir)
listing = dir(fullfile(genDir, "**", "*"));
listing = listing(~[listing.isdir]);
files = struct('path', {}, 'category', {}, 'bytes', {}, 'sha256', {});
for k = 1:numel(listing)
    rel = string(strrep(fullfile(listing(k).folder, listing(k).name), genDir + string(filesep), ""));
    if rel == "code_generation_manifest.json", continue; end
    files(end + 1) = struct('path', rel, 'category', category(rel), 'bytes', listing(k).bytes, ... %#ok<AGROW>
        'sha256', string(file_sha256(fullfile(genDir, rel)))); %#ok<AGROW>
end
[~, order] = sort(string({files.path}));
files = files(order);
end

function c = category(rel)
c = "other";
for name = ["source", "include", "arxml", "coder_report", "rte_stub", "static_analysis"]
    if startsWith(rel, name + "/"), c = name; end
end
if rel == "build.log", c = "log"; end
end

function s = overridesToStruct(overrides)
s = struct();
for k = 1:size(overrides, 1)
    s.(overrides{k, 1}) = overrides{k, 2};
end
end

function t = toolInfo(analysis)
t = struct('matlab', string(version('-release')), 'gcc', "", 'clangTidy', "");
if ~isempty(analysis)
    t.gcc = analysis.tools.gcc;
    t.clangTidy = analysis.tools.clangTidy;
end
end

function inc = externalIncludes(analysis)
inc = strings(0);
if ~isempty(analysis), inc = analysis.externalIncludes; end
end

function writeReport(path, out, metrics, hasCode)
fid = fopen(path, "w");
closer = onCleanup(@() fclose(fid));
fprintf(fid, "# Stage 11 — AUTOSAR C Code Generation Report\n\n");
fprintf(fid, "- Run: `%s` (%s)\n- Status: **%s**\n", out.runId, out.generatedAt, out.status);
fprintf(fid, "- Model: `%s`\n- Model SHA-256: `%s`\n", out.modelFile, out.modelFileSha256);
if hasCode
    s = out.gen.settings;
    fprintf(fid, "- Code package: [%s](../%s)\n", out.genDirRel, out.genDirRel);
    if isfield(s, 'SystemTargetFile')
    fprintf(fid, "- Configuration: %s, AUTOSAR %s, %s, %s solver `%s` step %s s, target `%s`\n", s.SystemTargetFile, ...
        s.AutosarSchemaVersion, s.TargetLang, s.SolverType, s.Solver, s.FixedStep, s.ProdHWDeviceType);
    end
    fprintf(fid, "- Generation time: %.0f s\n", metrics.generationSeconds);
    fprintf(fid, "- Files: %d (C: %d, headers: %d, ARXML: %d); generated source lines: %d\n", metrics.files, ...
        metrics.cFiles, metrics.headerFiles, metrics.arxmlFiles, metrics.sourceLines);
    fprintf(fid, "- gcc warnings: %d; static-analysis findings: %d; requirements traced into code: %d of %d\n", ...
        metrics.gccWarnings, metrics.staticAnalysisFindings, metrics.requirementsTraced, numel(out.requirementIds));
end
fprintf(fid, "- Checks: %d; errors: %d; warnings: %d\n\n", metrics.checks, metrics.errors, metrics.warnings);
fprintf(fid, "## Checks\n\n| Check | Description | Result | Errors | Warnings |\n|---|---|---|---|---|\n");
for c = out.checks(:)'
    fprintf(fid, "| `%s` | %s | %s | %d | %d |\n", c.id, c.title, upper(c.outcome), c.errors, c.warnings);
end
fprintf(fid, "\n## Findings\n\n");
if isempty(out.findings)
    fprintf(fid, "None.\n");
else
    for f = out.findings(:)'
        fprintf(fid, "- **%s** `%s` %s: %s\n", upper(f.severity), f.check, f.location, f.message);
    end
end
if ~isempty(out.errors) && isempty(out.checks)
    fprintf(fid, "\n## Errors\n\n");
    for e = out.errors(:)'
        fprintf(fid, "- %s\n", e);
    end
end
if hasCode && ~isempty(out.overrides)
    fprintf(fid, "\n## Settings Overridden In Memory\n\n| Parameter | Saved value | Used for generation |\n|---|---|---|\n");
    for k = 1:size(out.overrides, 1)
        saved = "";
        if isfield(out.gen.settings, out.overrides{k, 1}), saved = out.gen.settings.(out.overrides{k, 1}); end
        fprintf(fid, "| `%s` | %s | %s |\n", out.overrides{k, 1}, saved, out.overrides{k, 2});
    end
end
fprintf(fid, "\n## Operating Information\n\n");
for a = out.information(:)'
    fprintf(fid, "- %s\n", a);
end
fprintf(fid, "\n## Delivery Limitations\n\n");
for a = out.limitations(:)'
    fprintf(fid, "- %s\n", a);
end
fprintf(fid, "\n## Unresolved Assumptions\n\n");
for a = out.assumptions(:)'
    fprintf(fid, "- %s\n", a);
end
end

function writeJson(path, value)
fid = fopen(path, "w");
fwrite(fid, jsonencode(value, "PrettyPrint", true));
fclose(fid);
end
