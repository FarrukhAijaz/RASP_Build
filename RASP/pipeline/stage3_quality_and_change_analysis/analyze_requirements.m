% analyze_requirements.m
% RASP Stage 3 — Requirements Quality and Change Analysis
% Reads the Stage 1 normalized dataset and determines whether requirements are
% sufficiently complete, and which requirements changed since the previous
% pipeline run, per RASP/Script.md Stage 3.
%
% Run:
%   matlab -batch "run('pipeline/stage3_quality_and_change_analysis/analyze_requirements.m')"

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
pipelineDir = fileparts(stageDir);
repoRoot = fileparts(pipelineDir);

requirementsDir = fullfile(repoRoot, "requirements");
reqJsonPath = fullfile(requirementsDir, "requirements.json");
manifestPath = fullfile(requirementsDir, "requirements_manifest.json");
baselinePath = fullfile(requirementsDir, "requirements_baseline.json");
approvalsPath = fullfile(requirementsDir, "quality_approvals.json");
impactPath = fullfile(requirementsDir, "impact_analysis.json");

records = jsondecode(fileread(reqJsonPath));
manifest = jsondecode(fileread(manifestPath));
currentIds = string({records.RequirementID});

if isfile(approvalsPath)
    approvalRecords = jsondecode(fileread(approvalsPath));
    if isempty(approvalRecords)
        approvedIds = strings(0);
    else
        approvedIds = string({approvalRecords.id});
    end
else
    approvedIds = strings(0);
end

% --- Actions 1-2: compare against the previous pipeline run ---
hasBaseline = isfile(baselinePath);
if hasBaseline
    baseline = jsondecode(fileread(baselinePath));
    if isempty(baseline.requirements)
        baselineIds = strings(0);
    else
        baselineIds = string({baseline.requirements.id});
    end
    sourceHashChanged = ~strcmp(string(baseline.sourceHash), string(manifest.sourceHash));
else
    baselineIds = strings(0);
    sourceHashChanged = true; % no previous run recorded yet
end

changeStatus = strings(1, numel(records));
contentHashes = strings(1, numel(records));
for i = 1:numel(records)
    reqId = string(records(i).RequirementID);
    contentHashes(i) = computeContentHash(string(records(i).Title) + "|" + string(records(i).Description));
    if ~hasBaseline || ~any(baselineIds == reqId)
        changeStatus(i) = "added";
    else
        priorEntry = baseline.requirements(baselineIds == reqId);
        if string(priorEntry(1).contentHash) == contentHashes(i)
            changeStatus(i) = "unchanged";
        else
            changeStatus(i) = "modified";
        end
    end
end
deletedIds = baselineIds(~ismember(baselineIds, currentIds));
impactedIds = currentIds(changeStatus == "added" | changeStatus == "modified");

% --- Actions 3-6: quality checks and classification, per requirement ---
% Heuristics are intentionally simple and documented here (and in the report)
% since Script.md does not prescribe an NLP algorithm for Stage 3:
%   - "ambiguous/incomplete": no shall/should/must, or a known vague phrase.
%   - "missing acceptance criteria": no explicit comparison operator (==, !=,
%     >=, <=) anywhere in the description.
%   - "missing verification method": lacking BOTH a normative statement and a
%     measurable condition (so no objective pass/fail test can be inferred).
%   - classification precedence: requiring review > testable > modelable.
MODAL_VERBS = ["shall", "should", "must"];
AMBIGUOUS_PHRASES = ["as appropriate", "etc.", "tbd", "tbc", "and/or", "as needed", "if necessary", "sufficient"];
COMPARISON_PATTERN = '==|~=|!=|>=|<=';

findings = struct('id', {}, 'finding', {}, 'detail', {});
classification = strings(1, numel(records));

for i = 1:numel(records)
    rec = records(i);
    reqId = string(rec.RequirementID);
    description = string(rec.Description);
    descLower = lower(description);

    hasModal = any(arrayfun(@(m) contains(descLower, m), MODAL_VERBS));
    if ~hasModal
        findings(end + 1) = struct('id', reqId, 'finding', "ambiguous_or_incomplete", ... %#ok<AGROW>
            'detail', "No normative statement (shall/should/must) found in the description.");
    end

    hitPhrases = AMBIGUOUS_PHRASES(arrayfun(@(p) contains(descLower, p), AMBIGUOUS_PHRASES));
    if ~isempty(hitPhrases)
        findings(end + 1) = struct('id', reqId, 'finding', "ambiguous_or_incomplete", ... %#ok<AGROW>
            'detail', "Ambiguous phrase(s) found: " + strjoin(hitPhrases, ", "));
    end

    hasMeasurableCondition = ~isempty(regexp(description, COMPARISON_PATTERN, 'once'));
    if ~hasMeasurableCondition
        findings(end + 1) = struct('id', reqId, 'finding', "missing_acceptance_criteria", ... %#ok<AGROW>
            'detail', "No explicit measurable condition (comparison operator) found in the description.");
    end

    if ~(hasMeasurableCondition && hasModal)
        findings(end + 1) = struct('id', reqId, 'finding', "missing_verification_method", ... %#ok<AGROW>
            'detail', "Cannot infer an objective pass/fail test: needs both a normative statement and a measurable condition.");
    end

    reqFindingTypes = strings(0);
    if ~isempty(findings)
        allFindingIds = [findings.id];
        reqFindingTypes = string({findings(allFindingIds == reqId).finding});
    end
    if any(reqFindingTypes == "ambiguous_or_incomplete")
        classification(i) = "requiring review";
    elseif hasMeasurableCondition && hasModal
        classification(i) = "testable";
    else
        classification(i) = "modelable";
    end
end

% --- Exit criteria ---
if isempty(findings)
    findingIds = strings(0);
    findingTypes = strings(0);
else
    findingIds = [findings.id];
    findingTypes = [findings.finding];
end
unresolvedMask = ~ismember(findingIds, approvedIds);
unresolvedIncompleteCount = sum(unresolvedMask & findingTypes == "ambiguous_or_incomplete");
unresolvedTotalCount = sum(unresolvedMask);

noMandatoryIncomplete = unresolvedIncompleteCount == 0;
allFindingsResolved = unresolvedTotalCount == 0;

% --- Write the impact analysis file (Action 7 / exit criterion 3) ---
impact = struct( ...
    'generatedAt', string(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ss')), ...
    'sourceHash', string(manifest.sourceHash), ...
    'sourceHashChangedSincePreviousRun', sourceHashChanged, ...
    'impactedRequirementIds', {cellstr(impactedIds)}, ...
    'addedIds', {cellstr(currentIds(changeStatus == "added"))}, ...
    'modifiedIds', {cellstr(currentIds(changeStatus == "modified"))}, ...
    'unchangedIds', {cellstr(currentIds(changeStatus == "unchanged"))}, ...
    'deletedIds', {cellstr(deletedIds)});
fidImpact = fopen(impactPath, "w");
cleanupImpact = onCleanup(@() fclose(fidImpact));
fwrite(fidImpact, jsonencode(impact, "PrettyPrint", true), "char");
clear cleanupImpact
impactWritten = isfile(impactPath);

overallPass = noMandatoryIncomplete && allFindingsResolved && impactWritten;

% --- Persist this run as the new baseline for the next comparison ---
baselineRecords = struct('id', cellstr(currentIds), 'contentHash', cellstr(contentHashes));
newBaseline = struct('generatedAt', string(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ss')), ...
    'sourceHash', string(manifest.sourceHash), 'requirements', baselineRecords);
fidBaseline = fopen(baselinePath, "w");
cleanupBaseline = onCleanup(@() fclose(fidBaseline));
fwrite(fidBaseline, jsonencode(newBaseline, "PrettyPrint", true), "char");
clear cleanupBaseline

% --- Reports ---
reportsDir = fullfile(repoRoot, "reports");

qualityReportPath = fullfile(reportsDir, "stage3_requirements_quality_report.md");
fidQ = fopen(qualityReportPath, "w");
cleanupQ = onCleanup(@() fclose(fidQ));
fprintf(fidQ, "# RASP Stage 3 — Requirements Quality Report\n\n");
fprintf(fidQ, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fidQ, "- Requirements analyzed: %d\n", numel(records));
fprintf(fidQ, "- Approvals file: %s\n\n", ifStr(isfile(approvalsPath), "requirements/quality_approvals.json (found)", "none found — see 'How to approve a finding' below"));
fprintf(fidQ, "## Classification\n\n");
fprintf(fidQ, "| ID | Title | Classification |\n|---|---|---|\n");
for i = 1:numel(records)
    fprintf(fidQ, "| %s | %s | %s |\n", string(records(i).RequirementID), string(records(i).Title), classification(i));
end
fprintf(fidQ, "\n## Findings\n\n");
if isempty(findings)
    fprintf(fidQ, "- None\n");
else
    fprintf(fidQ, "| ID | Finding | Detail | Resolved |\n|---|---|---|---|\n");
    for i = 1:numel(findings)
        isApproved = any(approvedIds == findings(i).id);
        fprintf(fidQ, "| %s | %s | %s | %s |\n", findings(i).id, findings(i).finding, findings(i).detail, ...
            ifStr(isApproved, "approved", "UNRESOLVED"));
    end
end
fprintf(fidQ, "\n## How to approve a finding\n\n");
fprintf(fidQ, "Create (or edit) `requirements/quality_approvals.json` as a JSON array:\n\n");
fprintf(fidQ, "    [{""id"": ""REQ-DTC-001"", ""approvedBy"": ""<name>"", ""approvedOn"": ""<date>"", ""reason"": ""<why this is acceptable as-is>""}]\n\n");
fprintf(fidQ, "Re-run this script afterward; approved findings no longer block the exit criteria below.\n");
fprintf(fidQ, "\n## Exit Criteria\n\n");
fprintf(fidQ, "| Criterion | Status |\n|---|---|\n");
fprintf(fidQ, "| No mandatory requirements are incomplete | %s (%d unresolved) |\n", passFailText(noMandatoryIncomplete), unresolvedIncompleteCount);
fprintf(fidQ, "| All unresolved quality findings are corrected or approved | %s (%d unresolved of %d total findings) |\n", passFailText(allFindingsResolved), unresolvedTotalCount, numel(findings));
fprintf(fidQ, "| Impacted-requirements list is available for later stages | %s |\n", passFailText(impactWritten));
fprintf(fidQ, "\n## Overall Status: %s\n", statusText(overallPass));
clear cleanupQ

changeReportPath = fullfile(reportsDir, "stage3_changed_requirements_report.md");
fidC = fopen(changeReportPath, "w");
cleanupC = onCleanup(@() fclose(fidC));
fprintf(fidC, "# RASP Stage 3 — Changed Requirements Report\n\n");
fprintf(fidC, "- Generated: %s\n", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fidC, "- Previous pipeline run found: %s\n", string(hasBaseline));
fprintf(fidC, "- Source hash changed since previous run: %s\n\n", string(sourceHashChanged));
fprintf(fidC, "## Added (%d)\n\n", sum(changeStatus == "added"));
writeIdList(fidC, currentIds(changeStatus == "added"));
fprintf(fidC, "\n## Modified (%d)\n\n", sum(changeStatus == "modified"));
writeIdList(fidC, currentIds(changeStatus == "modified"));
fprintf(fidC, "\n## Unchanged (%d)\n\n", sum(changeStatus == "unchanged"));
writeIdList(fidC, currentIds(changeStatus == "unchanged"));
fprintf(fidC, "\n## Deleted — in previous run, absent from current source (%d)\n\n", numel(deletedIds));
writeIdList(fidC, deletedIds);
clear cleanupC

fprintf("Stage 3 %s. %d requirement(s): %d added, %d modified, %d unchanged, %d deleted. %d unresolved finding(s).\n", ...
    statusText(overallPass), numel(records), sum(changeStatus == "added"), sum(changeStatus == "modified"), ...
    sum(changeStatus == "unchanged"), numel(deletedIds), unresolvedTotalCount);
fprintf("Reports: %s , %s\nImpact analysis: %s\n", qualityReportPath, changeReportPath, impactPath);

function writeIdList(fid, ids)
if isempty(ids)
    fprintf(fid, "- None\n");
else
    for i = 1:numel(ids)
        fprintf(fid, "- %s\n", ids(i));
    end
end
end

function s = ifStr(cond, a, b)
if cond
    s = a;
else
    s = b;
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

function h = computeContentHash(str)
md = java.security.MessageDigest.getInstance('SHA-256');
bytes = unicode2native(char(str), 'UTF-8');
md.update(bytes);
h = lower(sprintf('%02x', typecast(md.digest(), 'uint8')));
end
