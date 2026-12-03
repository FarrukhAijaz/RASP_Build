function result = validate_traceability(modelFile, elements, reqSetPath, requirements, impactedIds, plannedTests, testFileExists, manifestCurrent)
%VALIDATE_TRACEABILITY Check requirement-to-model traceability from the saved link set.
%   Reads the links back from the Simulink Requirements link set (not from the
%   generator state) and returns a struct with the checks, per-link records and the
%   missing and orphan link lists.
%   requirements: Active requirements (RequirementID, Title, Description).
%   plannedTests: containers.Map requirement ID -> cellstr of test IDs.

[~, modelName] = fileparts(modelFile);
load_system(modelFile);
reqSet = slreq.load(reqSetPath);

activeIds = string({requirements.RequirementID});
hashes = containers.Map('KeyType', 'char', 'ValueType', 'char');
for i = 1:numel(requirements)
    hashes(char(requirements(i).RequirementID)) = content_hash( ...
        string(requirements(i).Title) + "|" + string(requirements(i).Description));
end

% Expected (element, requirement) pairs from the Stage 4 manifest.
expected = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(elements)
    if is_link_required(elements(i))
        for reqId = string(elements(i).requirements(:))'
            expected(char(string(elements(i).sid) + "|" + reqId)) = elements(i);
        end
    end
end

% Requirements present in the requirement set with current content.
setMissing = strings(0);
setDiffers = strings(0);
for id = activeIds
    match = find(reqSet, "Type", "Requirement", "Id", char(id));
    if isempty(match)
        setMissing(end + 1) = id; %#ok<AGROW>
    else
        h = content_hash(string(match(1).Summary) + "|" + string(match(1).Description));
        if ~strcmp(h, hashes(char(id)))
            setDiffers(end + 1) = id; %#ok<AGROW>
        end
    end
end

% Read the links back.
linkSet = find_model_link_set(modelName);
linkRecords = struct('sourceSid', {}, 'sourcePath', {}, 'requirementId', {}, 'resolved', {}, ...
    'type', {}, 'recordedHash', {}, 'issues', {});
if ~isempty(linkSet)
    links = linkSet.getLinks();
    for i = 1:numel(links)
        src = links(i).source;
        dst = links(i).destination;
        sid = char(string(modelName) + string(src.id));
        reqId = char(string(dst.id));
        issues = strings(0);
        resolved = logical(isResolved(links(i)));
        if ~resolved
            issues(end + 1) = "broken"; %#ok<AGROW>
        end
        if ~expected.isKey([sid '|' reqId])
            issues(end + 1) = "orphan"; %#ok<AGROW>
        end
        recorded = regexp(char(links(i).Description), 'reqHash=([0-9a-f]{64})', 'tokens', 'once');
        recorded = string(recorded);
        if isempty(recorded)
            recorded = "";
        end
        if hashes.isKey(reqId) && ~strcmp(recorded, hashes(reqId))
            issues(end + 1) = "stale"; %#ok<AGROW>
        end
        path = "";
        try
            path = string(Simulink.ID.getFullName(sid));
        catch
        end
        linkRecords(end + 1) = struct('sourceSid', sid, 'sourcePath', char(path), ...
            'requirementId', reqId, 'resolved', resolved, 'type', char(links(i).Type), ...
            'recordedHash', char(recorded), 'issues', {cellstr(issues)}); %#ok<AGROW>
    end
end

linkKeys = strings(1, numel(linkRecords));
for i = 1:numel(linkRecords)
    linkKeys(i) = string(linkRecords(i).sourceSid) + "|" + string(linkRecords(i).requirementId);
end
expectedKeys = string(keys(expected));
missingKeys = setdiff(expectedKeys, linkKeys);
missing = struct('sourceSid', {}, 'sourcePath', {}, 'kind', {}, 'requirementId', {});
for k = missingKeys
    el = expected(char(k));
    parts = split(k, "|");
    missing(end + 1) = struct('sourceSid', char(el.sid), 'sourcePath', char(el.path), ...
        'kind', char(el.kind), 'requirementId', char(parts(2))); %#ok<AGROW>
end

hasIssue = @(name) arrayfun(@(r) any(string(r.issues) == name), linkRecords);
broken = linkRecords(hasIssue("broken"));
orphans = linkRecords(hasIssue("orphan"));
stale = linkRecords(hasIssue("stale"));

% Requirements with no link at all.
linkedIds = unique(string({linkRecords.requirementId}));
unlinkedReqs = setdiff(activeIds, linkedIds);

% Changed requirements must carry current links.
unrelinked = strings(0);
for id = string(impactedIds(:))'
    idStale = ~isempty(stale) && any(string({stale.requirementId}) == id);
    if ~any(linkedIds == id) || idStale
        unrelinked(end + 1) = id; %#ok<AGROW>
    end
end

% Planned tests per requirement.
untested = strings(0);
for id = activeIds
    if ~plannedTests.isKey(char(id)) || isempty(plannedTests(char(id)))
        untested(end + 1) = id; %#ok<AGROW>
    end
end

checks = struct('name', {}, 'severity', {}, 'passed', {}, 'detail', {});
checks = addCheck(checks, "model_matches_current_requirements", "error", manifestCurrent, ...
    ifText(manifestCurrent, "Stage 4 manifest was generated from the current requirements source hash.", ...
    "Stage 4 manifest was generated from a different requirements source; re-run Stage 4."));
checks = addCheck(checks, "active_requirements_in_set", "error", isempty(setMissing) && isempty(setDiffers), ...
    ifText(isempty(setMissing) && isempty(setDiffers), "Every active requirement exists in the requirement set with current content.", ...
    "Missing: " + joinOrNone(setMissing) + "; content differs: " + joinOrNone(setDiffers)));
checks = addCheck(checks, "requirements_linked_to_model", "error", isempty(unlinkedReqs), ...
    ifText(isempty(unlinkedReqs), "Every active requirement links to at least one model element.", ...
    "No link: " + joinOrNone(unlinkedReqs)));
checks = addCheck(checks, "required_elements_linked", "error", isempty(missing), ...
    ifText(isempty(missing), "Every link-required model element carries a link for each mapped requirement.", ...
    sprintf("%d element/requirement pairs have no link.", numel(missing))));
checks = addCheck(checks, "no_broken_links", "error", isempty(broken), ...
    ifText(isempty(broken), "All links resolve to an existing model element and requirement.", ...
    sprintf("%d links do not resolve.", numel(broken))));
checks = addCheck(checks, "no_orphan_links", "error", isempty(orphans), ...
    ifText(isempty(orphans), "Every link matches a Stage 4 manifest mapping.", ...
    sprintf("%d links have no matching manifest mapping.", numel(orphans))));
checks = addCheck(checks, "no_stale_links", "error", isempty(stale), ...
    ifText(isempty(stale), "Every link was made against the current requirement text.", ...
    sprintf("%d links were made against older requirement text.", numel(stale))));
checks = addCheck(checks, "changed_requirements_relinked", "error", isempty(unrelinked), ...
    ifText(isempty(unrelinked), "All changed requirements (" + string(numel(impactedIds)) + ") carry current links.", ...
    "Not re-linked: " + joinOrNone(unrelinked)));
if testFileExists
    checks = addCheck(checks, "testable_requirements_have_planned_test", "error", isempty(untested), ...
        ifText(isempty(untested), "Every active requirement has at least one planned test.", ...
        "No planned test: " + joinOrNone(untested)));
else
    checks = addCheck(checks, "testable_requirements_have_planned_test", "warning", false, ...
        "tests/test_cases.xlsx is not available yet (provided before Stage 8); test-level traceability is pending for: " + joinOrNone(untested));
end

result = struct('checks', checks, 'links', linkRecords, 'missing', missing, 'orphans', orphans, ...
    'broken', broken, 'stale', stale, 'unlinkedRequirements', {cellstr(unlinkedReqs)}, ...
    'untestedRequirements', {cellstr(untested)});
end

function checks = addCheck(checks, name, severity, passed, detail)
checks(end + 1) = struct('name', char(name), 'severity', char(severity), 'passed', logical(passed), 'detail', char(detail));
end

function text = joinOrNone(list)
if isempty(list)
    text = "none";
else
    text = strjoin(string(list), ", ");
end
end

function text = ifText(condition, a, b)
if condition
    text = a;
else
    text = b;
end
end
