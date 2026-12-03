% ingest_requirements.m
% RASP Stage 1 — Requirements Ingestion
% Parses the pilot source (requirements/requirements.txt, iACC DTC Manager) into
% a normalized requirement dataset, per RASP/Script.md Stage 1.
%
% Blocks with no shall/should/must statement are component context, not
% requirements (Stage 3 gate decision on REQ-DTC-001, 2026-10-15): they are
% excluded from requirements.json and captured in component_descriptions.json
% instead, never silently dropped.
%
% Run:
%   matlab -batch "run('pipeline/stage1_requirements_ingestion/ingest_requirements.m')"

PARSER_VERSION = "1.0.0";
BLOCK_MARKER = "Created on H84X System Engineering"; % per-block metadata anchor used by this export format

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
pipelineDir = fileparts(stageDir);
repoRoot = fileparts(pipelineDir);

config = jsondecode(fileread(fullfile(repoRoot, "pipeline", "pipeline_config.json")));
sourceRelPath = string(config.requirementsSources.primary);
sourcePath = fullfile(repoRoot, sourceRelPath);
systemTag = string(config.namingConventions.requirementId.systemTag);

% Read raw bytes (for hashing) and decode as UTF-8 text (for parsing) separately,
% so the hash matches the file's actual on-disk bytes rather than in-memory char codes.
fidRaw = fopen(sourcePath, 'r');
rawBytes = fread(fidRaw, Inf, '*uint8');
fclose(fidRaw);
rawText = native2unicode(rawBytes.', 'UTF-8');

lines = splitlines(string(rawText));
if numel(lines) > 0 && lines(end) == ""
    lines(end) = [];
end

hasContent = @(l) ~isempty(regexp(l, '[A-Za-z0-9]', 'once'));

trimmedLines = strtrim(lines);
markerIdx = find(trimmedLines == BLOCK_MARKER);
if isempty(markerIdx)
    error("ingest_requirements:noBlocksFound", ...
        "No '%s' markers found in %s; cannot identify requirement blocks.", BLOCK_MARKER, sourceRelPath);
end

numBlocks = numel(markerIdx);
titleLineIdx = zeros(numBlocks, 1);
for b = 1:numBlocks
    i = markerIdx(b) - 1;
    while i >= 1 && ~hasContent(trimmedLines(i))
        i = i - 1;
    end
    if i < 1
        error("ingest_requirements:noTitleFound", ...
            "Could not find a title line before the marker at line %d.", markerIdx(b));
    end
    titleLineIdx(b) = i;
end

MODAL_VERBS = ["shall", "should", "must"];

records = struct('RequirementID', {}, 'Title', {}, 'Description', {}, 'Type', {}, ...
    'Priority', {}, 'SafetyLevel', {}, 'Source', {}, 'Version', {}, 'Status', {});
descriptions = struct('DescriptionID', {}, 'Title', {}, 'Description', {}, 'Source', {});

for b = 1:numBlocks
    bodyStart = markerIdx(b) + 1;
    if b < numBlocks
        bodyEnd = titleLineIdx(b + 1) - 1;
    else
        bodyEnd = numel(lines);
    end
    bodyLines = trimmedLines(bodyStart:bodyEnd);
    bodyLines = bodyLines(arrayfun(hasContent, bodyLines));
    description = strjoin(bodyLines, newline);

    title = trimmedLines(titleLineIdx(b));
    sourceRef = sprintf("%s:L%d-L%d", sourceRelPath, titleLineIdx(b), bodyEnd);
    descLower = lower(description);
    isNormative = any(arrayfun(@(m) contains(descLower, m), MODAL_VERBS));

    % Block position b is kept as the ID suffix even for excluded blocks, so
    % REQ-<SYSTEM>-NNN stays stable for the requirements around it across runs.
    if ~isNormative
        descId = sprintf("DESC-%s-%03d", systemTag, b);
        descriptions(end + 1) = struct( ... %#ok<AGROW>
            'DescriptionID', descId, 'Title', title, 'Description', description, 'Source', sourceRef);
        continue
    end

    reqId = sprintf("REQ-%s-%03d", systemTag, b);
    records(end + 1) = struct( ... %#ok<AGROW>
        'RequirementID', reqId, ...
        'Title', title, ...
        'Description', description, ...
        'Type', "diagnostic", ...
        'Priority', "Medium", ...
        'SafetyLevel', "", ...
        'Source', sourceRef, ...
        'Version', 1, ...
        'Status', "Active");
end

defaultedFields = [
    "Priority (defaulted to 'Medium' for all rows; not provided by the source text)"
    "SafetyLevel (left blank; not provided by the source text — Script.md marks it 'if applicable')"
];

% --- Exit criterion 1: all active requirements have stable unique IDs ---
allIds = [records.RequirementID];
idsUnique = numel(allIds) == numel(unique(allIds));
idsStable = all(strlength(allIds) > 0);

% --- Exit criterion 2: no mandatory fields are missing ---
mandatoryFields = ["RequirementID", "Title", "Description", "Type", "Priority", "Source", "Version", "Status"];
missingFieldReport = strings(0);
for i = 1:numel(records)
    for f = mandatoryFields
        val = records(i).(char(f));
        isMissing = (isstring(val) && strlength(val) == 0) || (ischar(val) && isempty(val));
        if isMissing
            missingFieldReport(end + 1) = sprintf("%s missing %s", records(i).RequirementID, f); %#ok<AGROW>
        end
    end
end
noMandatoryMissing = isempty(missingFieldReport);

% --- Write normalized outputs ---
requirementsDir = fullfile(repoRoot, "requirements");
reqTable = struct2table(records);
xlsxPath = fullfile(requirementsDir, "requirements_normalized.xlsx");
if isfile(xlsxPath)
    % writetable() only overwrites the cells it writes; it does not truncate a
    % pre-existing sheet, so a run with fewer rows than last time would
    % otherwise leave stale trailing rows behind. Delete first so every run
    % reflects the current record count exactly.
    delete(xlsxPath);
end
writetable(reqTable, xlsxPath);

jsonPath = fullfile(requirementsDir, "requirements.json");
fidJson = fopen(jsonPath, "w");
cleanupJson = onCleanup(@() fclose(fidJson));
fwrite(fidJson, jsonencode(records, "PrettyPrint", true), "char");
clear cleanupJson

descriptionsPath = fullfile(requirementsDir, "component_descriptions.json");
fidDesc = fopen(descriptionsPath, "w");
cleanupDesc = onCleanup(@() fclose(fidDesc));
fwrite(fidDesc, jsonencode(descriptions, "PrettyPrint", true), "char");
clear cleanupDesc

% --- Source hash (SHA-256 over raw on-disk bytes) ---
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(rawBytes);
hashBytes = typecast(md.digest(), 'uint8');
sourceHash = lower(sprintf('%02x', hashBytes));

% --- Source revision (last git commit that touched the source file) ---
[gitStatus, gitOut] = system(sprintf('git --no-pager -C "%s" log -1 --format=%%H -- "%s"', repoRoot, sourceRelPath));
sourceRevision = strtrim(string(gitOut));
if gitStatus ~= 0 || strlength(sourceRevision) == 0
    sourceRevision = "unknown (not yet committed)";
end

% --- Machine-readable manifest (so downstream stages don't have to scrape the .md report) ---
manifest = struct( ...
    'generatedAt', string(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ss')), ...
    'sourceRelPath', sourceRelPath, ...
    'sourceHash', sourceHash, ...
    'sourceHashAlgorithm', "SHA-256", ...
    'sourceRevision', sourceRevision, ...
    'parserVersion', PARSER_VERSION, ...
    'blocksParsed', numBlocks, ...
    'requirementCount', numel(records), ...
    'excludedDescriptionCount', numel(descriptions));
manifestPath = fullfile(requirementsDir, "requirements_manifest.json");
fidManifest = fopen(manifestPath, "w");
cleanupManifest = onCleanup(@() fclose(fidManifest));
fwrite(fidManifest, jsonencode(manifest, "PrettyPrint", true), "char");
clear cleanupManifest

% --- Exit criterion 3: normalized file passes schema validation ---
try
    rt = readtable(xlsxPath, "TextType", "string");
    expectedColumns = ["RequirementID", "Title", "Description", "Type", "Priority", "SafetyLevel", "Source", "Version", "Status"];
    schemaOk = isequal(string(rt.Properties.VariableNames), expectedColumns) && height(rt) == numel(records);
catch
    schemaOk = false;
end

overallPass = idsUnique && idsStable && noMandatoryMissing && schemaOk;

% --- Write ingestion report ---
reportPath = fullfile(repoRoot, "reports", "stage1_requirements_ingestion_report.md");
fidReport = fopen(reportPath, "w");
cleanupReport = onCleanup(@() fclose(fidReport));
fprintf(fidReport, "# RASP Stage 1 — Requirements Ingestion Report\n\n");
fprintf(fidReport, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fidReport, "- Source file: %s\n", sourceRelPath);
fprintf(fidReport, "- Source SHA-256: %s\n", sourceHash);
fprintf(fidReport, "- Source git revision: %s\n", sourceRevision);
fprintf(fidReport, "- Parser version: %s\n", PARSER_VERSION);
fprintf(fidReport, "- Blocks parsed: %d (requirements: %d, excluded component descriptions: %d)\n\n", numBlocks, numel(records), numel(descriptions));

fprintf(fidReport, "## Requirements\n\n");
fprintf(fidReport, "| ID | Title | Type |\n|---|---|---|\n");
for i = 1:numel(records)
    fprintf(fidReport, "| %s | %s | %s |\n", records(i).RequirementID, records(i).Title, records(i).Type);
end

fprintf(fidReport, "\n## Defaulted Fields (not present in source)\n\n");
for i = 1:numel(defaultedFields)
    fprintf(fidReport, "- %s\n", defaultedFields(i));
end

fprintf(fidReport, "\n## Component Descriptions (excluded from requirement set)\n\n");
fprintf(fidReport, "No shall/should/must statement found, so these are kept as context, not requirements (Stage 3 gate decision on REQ-DTC-001, 2026-10-15).\n\n");
if isempty(descriptions)
    fprintf(fidReport, "- None\n");
else
    fprintf(fidReport, "| ID | Title | Source |\n|---|---|---|\n");
    for i = 1:numel(descriptions)
        fprintf(fidReport, "| %s | %s | %s |\n", descriptions(i).DescriptionID, descriptions(i).Title, descriptions(i).Source);
    end
end

fprintf(fidReport, "\n## Exit Criteria\n\n");
fprintf(fidReport, "| Criterion | Status |\n|---|---|\n");
fprintf(fidReport, "| All active requirements have stable unique IDs | %s |\n", passFailText(idsUnique && idsStable));
fprintf(fidReport, "| No mandatory fields are missing | %s |\n", passFailText(noMandatoryMissing));
fprintf(fidReport, "| Normalized file passes schema validation | %s |\n", passFailText(schemaOk));
fprintf(fidReport, "\n## Overall Status: %s\n", statusText(overallPass));
clear cleanupReport

fprintf("Stage 1 ingestion %s. %d requirement(s) written to %s and %s (%d block(s) excluded as component descriptions -> %s).\nReport: %s\n", ...
    statusText(overallPass), numel(records), xlsxPath, jsonPath, numel(descriptions), descriptionsPath, reportPath);

function s = statusText(isPass)
if isPass
    s = "PASSED";
else
    s = "FAILED";
end
end

function s = passFailText(isPass)
if isPass
    s = "PASS";
else
    s = "FAIL";
end
end
