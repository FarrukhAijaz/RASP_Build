function [checks, findings, rows] = verify_test_file(ctx)
%VERIFY_TEST_FILE Reload the saved test file and check it against the normalized dataset.
%   ctx: testFile, modelName, harnessName, tests, scenarios, expectedInputMap (scenario -> file).
%   Returns the check summary, findings and one traceability row per test case read back from disk.

rec = check_recorder();
rec.check("T9-01", "Test file exists and reloads", "");
rec.check("T9-02", "One test suite per requirement", "");
rec.check("T9-03", "Every dataset test ID has exactly one test case", "");
rec.check("T9-04", "Test cases use the model harness, a stop time and mapped inputs", "");
rec.check("T9-05", "Custom assessment is enabled for every test case", "");
rec.check("T9-06", "Every test case links to its requirement", "");
rec.check("T9-07", "Model harness opens and compiles", "");
rec.check("T9-08", "Test case expected values match the dataset", "");

tests = ctx.tests;
rows = struct('testId', {}, 'requirementId', {}, 'suite', {}, 'stopTime', {}, 'harness', {}, ...
    'inputStatus', {}, 'assessmentEnabled', {}, 'linkedRequirement', {}, 'enabled', {});

if ~isfile(ctx.testFile)
    rec.fail("T9-01", string(ctx.testFile), "The test file was not written.");
    [checks, findings] = rec.summary();
    return
end
try
    sltest.testmanager.close;
    tf = sltest.testmanager.load(char(ctx.testFile));
    closer = onCleanup(@() sltest.testmanager.close);
    rec.pass("T9-01");
catch err
    rec.fail("T9-01", string(ctx.testFile), "Cannot reload the test file: " + string(err.message));
    [checks, findings] = rec.summary();
    return
end

suites = tf.getTestSuites;
expectedReqs = unique(string({tests.requirementId}), "stable");
if isequal(string({suites.Name}), expectedReqs)
    rec.pass("T9-02");
else
    rec.fail("T9-02", "suites", "Suites " + strjoin(string({suites.Name}), ", ") + " differ from requirements " + strjoin(expectedReqs, ", ") + ".");
end

seen = strings(0);
for si = 1:numel(suites)
    s = suites(si);
    cases = s.getTestCases;
    for ci = 1:numel(cases)
        tc = cases(ci);
        id = string(tc.Name);
        seen(end + 1) = id; %#ok<AGROW>
        k = find(string({tests.testId}) == id, 1);
        if isempty(k)
            rec.fail("T9-03", id, "Test case has no matching dataset test ID.");
            continue
        end
        t = tests(k);
        scen = ctx.scenarios(string({ctx.scenarios.name}) == string(t.scenario));
        expectedStop = scen.stopTime(string(scen.testIds) == id);

        harness = string(tc.getProperty("HarnessName"));
        owner = string(tc.getProperty("HarnessOwner"));
        model = string(tc.getProperty("Model"));
        stop = double(tc.getProperty("StopTime"));
        inputs = tc.getInputs;
        status = "";
        file = "";
        if ~isempty(inputs)
            status = string(inputs(1).MappingStatus);
            file = string(inputs(1).FilePath);
        end
        ok = harness == ctx.harnessName && owner == ctx.modelName && model == ctx.modelName ...
            && abs(stop - expectedStop) < 1e-9 && startsWith(status, "Successfully") ...
            && endsWith(strrep(file, "\", "/"), scen.inputRelative);
        if ok
            rec.pass("T9-04");
        else
            rec.fail("T9-04", id, sprintf("model=%s harness=%s owner=%s stop=%g (expected %g) input=%s status=%s", ...
                model, harness, owner, stop, expectedStop, file, status));
        end

        criteria = tc.getCustomCriteria;
        enabled = logical(criteria.Enabled);
        if enabled
            rec.pass("T9-05");
        else
            rec.fail("T9-05", id, "Custom criteria is disabled.");
        end

        linked = strings(0);
        for r = tc.Requirements(:)'
            token = regexp(string(r.description), "^(REQ-[A-Z]+-\d{3})", "tokens", "once");
            if ~isempty(token) && string(r.doc) == "project_requirements.slreqx"
                linked(end + 1) = string(token{1}); %#ok<AGROW>
            end
        end
        if isequal(linked, string(t.requirementId))
            rec.pass("T9-06");
        else
            rec.fail("T9-06", id, "Linked requirements [" + strjoin(linked, ", ") + "] differ from " + string(t.requirementId) + ".");
        end

        names = string(fieldnames(t.expectedOutputs))';
        code = string(criteria.Callback);
        match = true;
        for n = names
            pattern = sprintf("double(sig.Data(end)), %s, 'AbsTol', %s", ...
                num2str(double(t.expectedOutputs.(n))), num2str(double(t.tolerance)));
            match = match && contains(code, pattern) && contains(code, "getElement('" + n + "')");
        end
        if match
            rec.pass("T9-08");
        else
            rec.fail("T9-08", id, "The assessment callback does not assert the dataset expected output.");
        end

        suiteName = string(s.Name);
        rows(end + 1) = struct('testId', id, 'requirementId', string(t.requirementId), 'suite', suiteName, ...
            'stopTime', stop, 'harness', harness, 'inputStatus', status, 'assessmentEnabled', enabled, ...
            'linkedRequirement', strjoin(linked, ";"), 'enabled', logical(tc.Enabled)); %#ok<AGROW>
        if suiteName ~= string(t.requirementId)
            rec.fail("T9-02", id, "Test case is in suite " + suiteName + " but verifies " + string(t.requirementId) + ".");
        end
    end
end
expectedIds = string({tests.testId});
missing = setdiff(expectedIds, seen);
extra = setdiff(seen, expectedIds);
if isempty(missing) && isempty(extra) && numel(seen) == numel(unique(seen))
    rec.pass("T9-03");
else
    rec.fail("T9-03", "test cases", "Missing: [" + strjoin(missing, ", ") + "] extra or duplicated: [" + strjoin(extra, ", ") + "].");
end

try
    sltest.harness.load(char(ctx.modelName), char(ctx.harnessName));
    set_param(char(ctx.harnessName), "SimulationCommand", "update");
    sltest.harness.close(char(ctx.modelName), char(ctx.harnessName));
    rec.pass("T9-07");
catch err
    rec.fail("T9-07", ctx.harnessName, "Harness does not open and compile: " + string(err.message));
end
[checks, findings] = rec.summary();
end
