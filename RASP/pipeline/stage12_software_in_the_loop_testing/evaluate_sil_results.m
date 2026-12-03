function [results, checks, findings, requirements] = evaluate_sil_results(in)
%EVALUATE_SIL_RESULTS Combine Test Manager SIL results with the reference simulation and run the Stage 12 checks.
%   in fields: tests, byId (test ID -> struct(outcome, suite, duration, requirements, diagnostics)), selectedIds,
%   ref (run_reference_simulation output), scope, hashes, config, comparison (compare_mil_sil), codeRows
%   (compare_generated_code). Returns one result row per dataset test, the check list, the findings
%   (severity error or warning) and the per-requirement verification status.

tests = in.tests;
ref = in.ref;
config = in.config;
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
    selected = any(id == in.selectedIds);
    r = ref.rows(refIds == id);
    row = struct('testId', id, 'requirementId', string(t.requirementId), 'suite', string(t.requirementId), ...
        'testLine', t.testLine, 'testType', string(t.testType), 'selected', selected, 'outcome', "NOT_SELECTED", ...
        'expected', r.expected, 'actual', r.actual, 'referenceMatch', r.match, 'durationSeconds', 0, ...
        'linkedRequirement', "", 'diagnostics', strings(0));
    if isKey(in.byId, char(id))
        tm = in.byId(char(id));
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

% S12-01 SIL configuration
f = findings(false(1, 0));
if config.solverType ~= "Fixed-step"
    f(end + 1) = add("S12-01", "error", "solver", "Solver type is " + config.solverType + "; SIL needs a fixed-step solver.");
end
if ~config.allCasesSil
    f(end + 1) = add("S12-01", "error", "test cases", "Not every test case is set to Software-in-the-Loop (SIL) mode: " + ...
        strjoin(config.caseModes, ", "));
end
if ~config.silBuildFound
    f(end + 1) = add("S12-01", "error", "SIL build", "No SIL wrapper (sil_main.c) was built; the tests did not run against compiled code.");
end
if ~isfield(config, 'hostProfileDeclared') || ~config.hostProfileDeclared
    f(end + 1) = add("S12-01", "warning", "host profile", ...
        "No explicit host-validation profile is declared; the legacy Linux SIL configuration remains unconfirmed.");
end
if config.hardwareOverridden && (~isfield(config, 'hostProfileDeclared') || ~config.hostProfileDeclared)
    f(end + 1) = add("S12-01", "warning", "ProdHWDeviceType", "Production hardware '" + config.savedHardware + ...
        "' does not match the host; '" + config.silHardware + "' was set in memory for the SIL run.");
end
checks = makeCheck("S12-01", "SIL configured and compiled code built (fixed-step solver, SIL mode on every case)", f);
findings = [findings, f];

% S12-02 nothing silently skipped
f = findings(false(1, 0));
for i = find(selectedMask)
    if ~any(results(i).outcome == ["Passed", "Failed"])
        f(end + 1) = add("S12-02", "error", results(i).testId, "Selected test did not execute (outcome " + results(i).outcome + ").");
    end
end
for i = find(~selectedMask)
    if results(i).outcome ~= "NOT_SELECTED"
        f(end + 1) = add("S12-02", "error", results(i).testId, "Unselected test ran or has an unexpected outcome " + results(i).outcome + ".");
    end
end
if in.scope == "ALL" && any(~selectedMask)
    f(end + 1) = add("S12-02", "error", "scope", "Scope ALL left tests unselected.");
end
if in.scope == "AFFECTED" && any(~selectedMask)
    f(end + 1) = add("S12-02", "warning", "scope", sprintf("%d test(s) were not selected (AFFECTED scope) and are reported as NOT_SELECTED.", sum(~selectedMask)));
end
checks(end + 1) = makeCheck("S12-02", "Every test is executed or explicitly not selected", f);
findings = [findings, f];

% S12-03 mandatory tests pass
f = findings(false(1, 0));
for i = find(outcomes == "Failed")
    f(end + 1) = add("S12-03", "error", results(i).testId, sprintf("Failed at line %d: expected %s, actual %s. %s", ...
        results(i).testLine, results(i).expected, results(i).actual, strjoin(results(i).diagnostics, " | "))); %#ok<AGROW>
end
checks(end + 1) = makeCheck("S12-03", "All executed SIL tests pass", f);
findings = [findings, f];

% S12-04 actual versus expected from the reference simulation
f = findings(false(1, 0));
if ref.stopEvent ~= "ReachedStopTime"
    f(end + 1) = add("S12-04", "error", "reference simulation", "Stop event was " + ref.stopEvent + ".");
end
if ref.loggedCycles ~= ref.cycles
    f(end + 1) = add("S12-04", "error", "reference simulation", sprintf("%d cycles logged, %d expected.", ref.loggedCycles, ref.cycles));
end
for i = find(~[results.referenceMatch])
    f(end + 1) = add("S12-04", "error", results(i).testId, "SIL reference simulation: expected " + results(i).expected + ", actual " + results(i).actual + "."); %#ok<AGROW>
end
checks(end + 1) = makeCheck("S12-04", "SIL outputs equal expected outputs (reference simulation)", f);
findings = [findings, f];

% S12-05 Test Manager agrees with the reference simulation
f = findings(false(1, 0));
for i = find(outcomes == "Passed" | outcomes == "Failed")
    if (outcomes(i) == "Passed") ~= results(i).referenceMatch
        f(end + 1) = add("S12-05", "error", results(i).testId, "Test Manager says " + outcomes(i) + " but the reference simulation " + ...
            ternary(results(i).referenceMatch, "matches", "differs from") + " the expected output."); %#ok<AGROW>
        if outcomes(i) == "Passed"
            results(i).diagnostics(end + 1) = "Test Manager reported Passed but the SIL reference simulation differs: expected " + ...
                results(i).expected + ", actual " + results(i).actual + ".";
            results(i).outcome = "Failed";
            outcomes(i) = "Failed";
        end
    end
end
checks(end + 1) = makeCheck("S12-05", "Test Manager outcomes agree with the reference comparison", f);
findings = [findings, f];

% S12-06 diagnostics of passed tests
f = findings(false(1, 0));
for i = find(outcomes == "Passed")
    if ~isempty(results(i).diagnostics)
        f(end + 1) = add("S12-06", "warning", results(i).testId, "Passed with messages: " + strjoin(results(i).diagnostics, " | ")); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("S12-06", "Passed tests produce no simulation errors or messages", f);
findings = [findings, f];

% S12-07 results linked to requirements
f = findings(false(1, 0));
for i = find(selectedMask & (outcomes == "Passed" | outcomes == "Failed"))
    if results(i).linkedRequirement ~= results(i).requirementId
        f(end + 1) = add("S12-07", "error", results(i).testId, "Result is linked to '" + results(i).linkedRequirement + ...
            "' but the dataset requirement is " + results(i).requirementId + "."); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("S12-07", "Every executed result is linked to its requirement", f);
findings = [findings, f];

% S12-08 requirement verification status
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
    if st == "Failed" || (in.scope == "ALL" && st ~= "Verified")
        f(end + 1) = add("S12-08", "error", reqId, "Requirement is " + st + sprintf(" (%d/%d tests passed).", p, n)); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("S12-08", "Every requirement is verified by passing SIL tests", f);
findings = [findings, f];

% S12-09 MIL/SIL equivalence
f = findings(false(1, 0));
cmp = in.comparison;
for p = cmp.problems(:)'
    f(end + 1) = add("S12-09", "error", "MIL/SIL comparison", p); %#ok<AGROW>
end
for s = cmp.signals(:)'
    if s.status ~= "EQUIVALENT"
        f(end + 1) = add("S12-09", "error", s.name, sprintf("MIL and SIL differ in %d of %d cycles (max difference %g, approved tolerance %g).", ...
            s.differingCycles, s.cycles, s.maxAbsDiff, s.tolerance)); %#ok<AGROW>
    end
end
if isempty(cmp.problems) && isempty(cmp.signals)
    f(end + 1) = add("S12-09", "error", "MIL/SIL comparison", "No signals were compared.");
end
checks(end + 1) = makeCheck("S12-09", "MIL and SIL outputs are equivalent within the approved tolerances in every cycle", f);
findings = [findings, f];

% S12-10 tested code equals the Stage 11 package
f = findings(false(1, 0));
if isempty(in.codeRows)
    f(end + 1) = add("S12-10", "error", "code package", "No Stage 11 files were compared with the SIL build.");
end
for r = in.codeRows(:)'
    if r.status ~= "IDENTICAL"
        f(end + 1) = add("S12-10", "error", r.file, "SIL-built code is " + r.status + " to the Stage 11 package: " + r.detail); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("S12-10", "Code run in SIL equals the Stage 11 code package (comments ignored)", f);
findings = [findings, f];

% S12-11 inputs unchanged
f = findings(false(1, 0));
h = in.hashes;
names = ["model", "test file", "harness", "input data", "MIL log"];
keys = ["model", "test", "harness", "mat", "milLog"];
for k = 1:numel(keys)
    if h.(keys(k) + "Before") ~= h.(keys(k) + "After")
        f(end + 1) = add("S12-11", "error", names(k), "The " + names(k) + " changed during SIL testing."); %#ok<AGROW>
    end
end
checks(end + 1) = makeCheck("S12-11", "Model, test file, harness, input data and MIL reference unchanged", f);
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
