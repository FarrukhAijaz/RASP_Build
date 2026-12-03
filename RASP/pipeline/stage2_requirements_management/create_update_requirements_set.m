% create_update_requirements_set.m
% RASP Stage 2 — Simulink Requirements Creation and Update
% Creates or updates requirements/project_requirements.slreqx from the Stage 1
% normalized dataset (requirements/requirements.json), per RASP/Script.md Stage 2.
%
% Run:
%   matlab -batch "run('pipeline/stage2_requirements_management/create_update_requirements_set.m')"

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
pipelineDir = fileparts(stageDir);
repoRoot = fileparts(pipelineDir);

requirementsDir = fullfile(repoRoot, "requirements");
reqJsonPath = fullfile(requirementsDir, "requirements.json");
manifestPath = fullfile(requirementsDir, "requirements_manifest.json");
reqSetPath = fullfile(requirementsDir, "project_requirements.slreqx");

sourceRecords = jsondecode(fileread(reqJsonPath));
manifest = jsondecode(fileread(manifestPath));

% Fields from the Stage 1 schema that have no native slreq.Requirement property
% (RequirementID -> Id, Title -> Summary, Description -> Description are native).
CUSTOM_ATTRS = ["ReqType", "Priority", "SafetyLevel", "SourceRef", "ReqVersion", "ReqStatus"];

reqSetExisted = isfile(reqSetPath);
if reqSetExisted
    rs = slreq.open(reqSetPath);
    existingAttrNames = string(rs.CustomAttributeNames);
    for a = CUSTOM_ATTRS
        if ~any(existingAttrNames == a)
            addAttribute(rs, a, "Edit");
        end
    end
else
    rs = slreq.new(reqSetPath);
    for a = CUSTOM_ATTRS
        addAttribute(rs, a, "Edit");
    end
end

sourceIds = string({sourceRecords.RequirementID});
sourceStatuses = string({sourceRecords.Status});

existingReqsBefore = find(rs, "Type", "Requirement");
if isempty(existingReqsBefore)
    existingIdsBefore = strings(0);
else
    existingIdsBefore = string({existingReqsBefore.Id});
end

addedIds = strings(0);
updatedIds = strings(0);
unchangedIds = strings(0);
deprecatedIds = strings(0);

% slreq.Requirement's native Type is a closed 3-value enum (Functional |
% Informational | Container) and does not include our Stage 1 Type vocabulary
% (functional/safety/diagnostic/interface/other), so our Type is kept verbatim
% in the "ReqType" custom attribute and mapped onto the native enum for display.
for i = 1:numel(sourceRecords)
    rec = sourceRecords(i);
    reqId = string(rec.RequirementID);
    match = find(rs, "Type", "Requirement", "Id", char(reqId));

    if isempty(match)
        req = add(rs, "id", char(reqId), "summary", char(string(rec.Title)));
        req.Description = char(string(rec.Description));
        addedIds(end + 1) = reqId; %#ok<AGROW>
    else
        req = match(1);
        changed = (string(req.Summary) ~= string(rec.Title)) || (string(req.Description) ~= string(rec.Description));
        req.Summary = char(string(rec.Title));
        req.Description = char(string(rec.Description));
        if changed
            updatedIds(end + 1) = reqId; %#ok<AGROW>
        else
            unchangedIds(end + 1) = reqId; %#ok<AGROW>
        end
    end

    if string(rec.Type) == "other"
        req.Type = "Informational";
    else
        req.Type = "Functional";
    end
    req.Keywords = string(rec.Type);

    setAttribute(req, "ReqType", char(string(rec.Type)));
    setAttribute(req, "Priority", char(string(rec.Priority)));
    setAttribute(req, "SafetyLevel", char(string(rec.SafetyLevel)));
    setAttribute(req, "SourceRef", char(string(rec.Source)));
    setAttribute(req, "ReqVersion", char(string(rec.Version)));
    setAttribute(req, "ReqStatus", char(string(rec.Status)));
end

% Requirements present before this run but no longer in the source -> deprecate,
% never hard-delete (preserves any links already drawn to them elsewhere).
removedIds = existingIdsBefore(~ismember(existingIdsBefore, sourceIds));
for i = 1:numel(removedIds)
    req = find(rs, "Type", "Requirement", "Id", char(removedIds(i)));
    if ~isempty(req) && string(getAttribute(req(1), "ReqStatus")) ~= "Deprecated"
        setAttribute(req(1), "ReqStatus", "Deprecated");
        deprecatedIds(end + 1) = removedIds(i); %#ok<AGROW>
    end
end

rs.Description = sprintf(['Imported from %s (SHA-256 %s, git revision %s, parser v%s). ', ...
    'Managed by pipeline/stage2_requirements_management/create_update_requirements_set.m — do not hand-edit Id values.'], ...
    manifest.sourceRelPath, manifest.sourceHash, manifest.sourceRevision, manifest.parserVersion);

save(rs);
close(rs);

% --- Exit criteria, checked on a FRESH reopen (not the in-memory handle) ---
rs2 = slreq.open(reqSetPath);
allReqs = find(rs2, "Type", "Requirement");
if isempty(allReqs)
    allIdsNow = strings(0);
else
    allIdsNow = string({allReqs.Id});
end

activeSourceIds = sourceIds(sourceStatuses == "Active");
everyActiveExists = all(ismember(activeSourceIds, allIdsNow));
noDuplicateIds = numel(allIdsNow) == numel(unique(allIdsNow));

opensClean = true;
opensCleanDetail = "all items resolved";
% NOTE: getAttribute() on items obtained from a bulk find(rs2,"Type","Requirement")
% array raised an internal "Dot indexing is not supported" error from
% slreq.data.ReqData/getCustomAttributeRegistries on this MATLAB install. Looking
% items up individually by Id (as below) avoids it and is also simply more robust.
try
    for i = 1:numel(allIdsNow)
        singleReq = find(rs2, "Id", char(allIdsNow(i)));
        probe = [char(singleReq.Id), char(singleReq.Summary), char(singleReq.Type), char(getAttribute(singleReq, "ReqType"))]; %#ok<NASGU>
    end
catch probeErr
    opensClean = false;
    opensCleanDetail = probeErr.message;
end
close(rs2);

overallPass = everyActiveExists && noDuplicateIds && opensClean;

% --- Reports ---
reportsDir = fullfile(repoRoot, "reports");

% Re-open once more for report content (previous handle is now closed).
rs3 = slreq.open(reqSetPath);

importReportPath = fullfile(reportsDir, "stage2_requirements_import_report.md");
fidImport = fopen(importReportPath, "w");
cleanupImport = onCleanup(@() fclose(fidImport));
fprintf(fidImport, "# RASP Stage 2 — Requirements Import Report\n\n");
fprintf(fidImport, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fidImport, "- Requirement set: %s\n", reqSetPath);
fprintf(fidImport, "- Requirement set existed before this run: %s\n", string(reqSetExisted));
fprintf(fidImport, "- Source dataset: requirements/requirements.json (manifest: requirements/requirements_manifest.json)\n");
fprintf(fidImport, "- Source hash: %s\n", string(manifest.sourceHash));
fprintf(fidImport, "- Source git revision: %s\n", string(manifest.sourceRevision));
fprintf(fidImport, "- Custom attributes registered: %s\n\n", strjoin(CUSTOM_ATTRS, ", "));
fprintf(fidImport, "## Requirements in Set\n\n");
fprintf(fidImport, "| ID | Summary | Native Type | ReqType | Status |\n|---|---|---|---|---|\n");
for i = 1:numel(allIdsNow)
    singleReq = find(rs3, "Id", char(allIdsNow(i)));
    fprintf(fidImport, "| %s | %s | %s | %s | %s |\n", string(singleReq.Id), string(singleReq.Summary), ...
        string(singleReq.Type), string(getAttribute(singleReq, "ReqType")), string(getAttribute(singleReq, "ReqStatus")));
end
fprintf(fidImport, "\n## Exit Criteria\n\n");
fprintf(fidImport, "| Criterion | Status |\n|---|---|\n");
fprintf(fidImport, "| Every active source requirement exists in the .slreqx file | %s |\n", passFailText(everyActiveExists));
fprintf(fidImport, "| No duplicate requirement IDs exist | %s |\n", passFailText(noDuplicateIds));
fprintf(fidImport, "| The .slreqx file opens without unresolved objects | %s (%s) |\n", passFailText(opensClean), opensCleanDetail);
fprintf(fidImport, "\n## Overall Status: %s\n", statusText(overallPass));
clear cleanupImport
close(rs3);

changeReportPath = fullfile(reportsDir, "stage2_requirement_change_report.md");
fidChange = fopen(changeReportPath, "w");
cleanupChange = onCleanup(@() fclose(fidChange));
fprintf(fidChange, "# RASP Stage 2 — Requirement Change Report\n\n");
fprintf(fidChange, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fidChange, "- Compared against: requirement set state before this run\n");
fprintf(fidChange, "- Change detection basis: Title (Summary) and Description equality\n\n");
fprintf(fidChange, "## Added (%d)\n\n", numel(addedIds));
writeIdList(fidChange, addedIds);
fprintf(fidChange, "\n## Updated (%d)\n\n", numel(updatedIds));
writeIdList(fidChange, updatedIds);
fprintf(fidChange, "\n## Unchanged (%d)\n\n", numel(unchangedIds));
writeIdList(fidChange, unchangedIds);
fprintf(fidChange, "\n## Deprecated — no longer in source (%d)\n\n", numel(deprecatedIds));
writeIdList(fidChange, deprecatedIds);
clear cleanupChange

fprintf("Stage 2 %s. %d requirement(s) in %s (added=%d, updated=%d, unchanged=%d, deprecated=%d).\n", ...
    statusText(overallPass), numel(allIdsNow), reqSetPath, numel(addedIds), numel(updatedIds), numel(unchangedIds), numel(deprecatedIds));
fprintf("Reports: %s , %s\n", importReportPath, changeReportPath);

function writeIdList(fid, ids)
if isempty(ids)
    fprintf(fid, "- None\n");
else
    for i = 1:numel(ids)
        fprintf(fid, "- %s\n", ids(i));
    end
end
end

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
