function [results, checks, findings, requirements] = evaluate_mil_results(tests, byId, selectedIds, ref, rs, runSummary, scope, hashes, config)
%EVALUATE_MIL_RESULTS Combine Test Manager results with the reference simulation and run the Stage 10 checks.
%   byId: containers.Map test ID -> struct(outcome, suite, duration, requirements, diagnostics).
%   ref: output of run_reference_simulation. Returns one result row per dataset test, the check list,
%   the findings (severity error or warning) and the per-requirement verification status.

findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
add = @(check, severity, location, message) struct('check', check, 'severity', severity, ...
    'location', string(location), 'message', string(message));

results = struct('testId', {}, 'requirementId', {}, 'suite', {}, 'testLine', {}, 'testType', {}, ...
    'selected', {}, 'outcome', {}, 'expected', {}, 'actual', {}, 'referenceMatch', {}, ...
    'durationSeconds', {}, 'linkedRequirement', {}, 'diagnostics', {});
refIds = [ref.rows.testId];
for i = 1:numel(tests)
    t = tests(i);
    id = string(t.testId);
    selected = any(id == selectedIds);
    r = ref.rows(refIds == id);
    row = struct('testId', id, 'requirementId', string(t.requirementId), 'suite', string(t.requirementId), ...
        'testLine', t.testLine, 'testType', string(t.testType), 'selected', selected, 'outcome', "NOT_SELECTED", ...
        'expected', r.expected, 'actual', r.actual, 'referenceMatch', r.match, 'durationSeconds', 0, ...
        'linkedRequirement', "", 'diagnostics', strings(0));
    if isKey(byId, char(id))
        tm = byId(char(id));
        row.suite = tm.suite;
        row.durationSeconds = tm.duration;
        row.linkedRequirement = strjoin(unique(tm.requirements(strlength(tm.requirements) > 0)), ",");
        row.diagnostics = tm.diagnostics;
        row.outcome = tm.outcome;
        if ~selected && tm.outcome == "Disabled"
            row.outcome = "NOT_SELECTED";
        end
    elseif selected
        row.outcome = "MISSING";
    end
    results(end + 1) = row; %#ok<AGROW>
end
outcomes = [results.outcome];
selectedMask = [results.selected];

% M10-01 MIL configuration
f = findings(false(1, 0));
if config.simulationMode ~= "normal"
    f(end + 1) = add("M10-01", "warning", config.release, "Model SimulationMode is " + config.simulationMode + ...
        "; Stage 10 forces Normal mode in memory for the test cases.");
end
if config.solverType ~= "Fixed-step"
    f(end + 1) = add("M10-01", "error", "solver", "Solver type is " + config.solverType + "; MIL needs a fixed-step solver.");
end
checks = makeCheck("M10-01", "Model configured for MIL (Normal mode, fixed-step)", f);
findings = [findings, f];

% M10-02 nothing silently skipped
f = findings(false(1, 0));
for i = find(selectedMask)
    if ~any(results(i).outcome == ["Passed", "Failed"])
        f(end + 1) = add("M10-02", "error", results(i).testId, "Selected test did not execute (outcome " + results(i).outcome + ").");
    end
end
for i = find(~selectedMask)
    if results(i).outcome ~= "NOT_SELECTED"
        f(end + 1) = add("M10-02", "error", results(i).testId, "Unselected test ran or has an unexpected outcome " + results(i).outcome + ".");
    end
end
if scope == "ALL" && any(~selectedMask)
    f(end + 1) = add("M10-02", "error", "scope", "Scope ALL left tests unselected.");
end
if scope == "AFFECTED" && any(~selectedMask)
    f(end + 1) = add("M10-02", "warning", "scope", sprintf("%d test(s) were not selected (AFFECTED scope) and are reported as NOT_SELECTED.", sum(~selectedMask)));
end
checks(end + 1) = makeCheck("M10-02", "Every test is executed or explicitly not selected", f);
findings = [findings, f];

% M10-03 mandatory tests pass
f = findings(false(1, 0));
for i = find(outcomes == "Failed")
    f(end + 1) = add("M10-03", "error", results(i).testId, sprintf("Failed at line %d: expected %s, actual %s. %s", ...
        results(i).testLine, results(i).expected, results(i).actual, strjoin(results(i).diagnostics, " | "))); %#ok<AGROW>
end
checks(end + 1) = makeCheck("M10-03", "All executed MIL tests pass", f);
findings = [findings, f];

% M10-04 actual versus expected from the reference simulation
f = findings(false(1, 0));
if ref.stopEvent ~= "ReachedStopTime"
    f(end + 1) = add("M10-04", "error", "reference simulation", "Stop event was " + ref.stopEvent + ".");
end
if ref.loggedCycles ~= ref.cycles
    f(end + 1) = add("M10-04", "error", "reference simulation", sprintf("%d cycles logged, %d expected.", ref.loggedCycles, ref.cycles));
end
for i = find(~[results.referenceMatch])
    f(end + 1) = add("M10-04", "error", results(i).testId, "Reference simulation: expected " + results(i).expected + ", actual " + results(i).actual + "."); %#ok<AGROW>
end
checks(end + 1) = makeCheck("M10-04", "Actual outputs equal expected outputs (reference simulation)", f);
findings = [findings, f];

% M10-05 Test Manager agrees with the reference simulation
f = findings(false(1, 0));
for i = find(outcomes == "Passed" | outcomes == "Failed")
    agreed = (outcomes(i) == "Passed") == results(i).referenceMatch;
    if ~agreed
        f(end + 1) = add("M10-05", "error", results(i).testId, "Test Manager says " + outcomes(i) + " but the reference simulation " + ...
            ternary(results(i).referenceMatch, "matches", "differs from") + " the expected output."); %#ok<AGROW>
        if outcomes(i) == "Passed"
            % Override a pass that the independent comparison contradicts, so status and diagnostics reflect it.
            results(i).diagnostics(end + 1) = "Test Manager reported Passed but the reference simulation differs: expected " + ...
                results(i).expected + ", actual " + results(i).actual + ".";
            results(i).outcome = "Failed";
            outcomes(i) = "Failed";
        end
    end
end
checks(end + 1) = makeCheck("M10-05", "Test Manager outcomes agree with the reference comparison", f);
findings = [findings, f];

% M10-06 diagnostics of passed tests
f = findings(false(1, 0));
for i = find(outcomes == "Passed")
    if ~isempty(results(i).diagnostics)
        f(end + 1) = add("M10-06", "warning", results(i).testId, "Passed with messages: " + strjoin(results(i).diagnostics, " | ")); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("M10-06", "Passed tests produce no simulation errors or messages", f);
findings = [findings, f];

% M10-07 results linked to requirements
f = findings(false(1, 0));
for i = find(selectedMask & (outcomes == "Passed" | outcomes == "Failed"))
    if results(i).linkedRequirement ~= results(i).requirementId
        f(end + 1) = add("M10-07", "error", results(i).testId, "Result is linked to '" + results(i).linkedRequirement + ...
            "' but the dataset requirement is " + results(i).requirementId + "."); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("M10-07", "Every executed result is linked to its requirement", f);
findings = [findings, f];

% M10-08 requirement verification status
requirements = struct('requirementId', {}, 'tests', {}, 'passed', {}, 'failed', {}, 'notRun', {}, 'status', {});
f = findings(false(1, 0));
for reqId = unique(string([results.requirementId]), "stable")
    mine = string([results.requirementId]) == reqId;
    n = sum(mine);
    p = sum(mine & outcomes == "Passed");
    x = sum(mine & outcomes == "Failed");
    nr = n - p - x;
    if x > 0
        st = "Failed";
    elseif p == n
        st = "Verified";
    elseif nr == n
        st = "Not selected";
    else
        st = "Incomplete";
    end
    requirements(end + 1) = struct('requirementId', reqId, 'tests', n, 'passed', p, 'failed', x, 'notRun', nr, 'status', st); %#ok<AGROW>
    if st == "Failed" || (scope == "ALL" && st ~= "Verified")
        f(end + 1) = add("M10-08", "error", reqId, "Requirement is " + st + sprintf(" (%d/%d tests passed).", p, n)); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("M10-08", "Every requirement is verified by passing tests", f);
findings = [findings, f];

% M10-09 inputs unchanged
f = findings(false(1, 0));
if hashes.modelBefore ~= hashes.modelAfter
    f(end + 1) = add("M10-09", "error", "model", "The model file changed during MIL testing.");
end
if hashes.testBefore ~= hashes.testAfter
    f(end + 1) = add("M10-09", "error", "test file", "The Test Manager file changed during MIL testing.");
end
if hashes.matBefore ~= hashes.matAfter
    f(end + 1) = add("M10-09", "error", "input data", "The input MAT file changed during MIL testing.");
end
checks(end + 1) = makeCheck("M10-09", "Model, test file and input data unchanged", f);
findings = [findings, f];
end

function c = makeCheck(id, title, f)
nErr = sum(string([f.severity]) == "error");
nWarn = sum(string([f.severity]) == "warning");
outcome = "pass";
if nErr > 0, outcome = "fail"; elseif nWarn > 0, outcome = "warning"; end
c = struct('id', string(id), 'title', string(title), 'outcome', outcome, 'errors', nErr, 'warnings', nWarn);
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
