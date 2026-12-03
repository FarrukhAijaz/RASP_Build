function summary = build_test_file(ctx)
%BUILD_TEST_FILE Create the Simulink Test file: one suite per requirement, one case per test ID.
%   ctx: testFile, modelName, harnessName, requirementSetPath, tests (struct array),
%   scenarios (struct: name, inputFile, endCycle, stopTime), baseSampleTime, testIds (per scenario order).
%   Each test case replays the scenario timeline up to the end of its own test line (stop time) and
%   asserts the expected outputs on the last sample with a custom criteria callback, so every case
%   is independent of the others yet reproduces the persisted state of the continuous scenario.

if isfile(ctx.testFile), delete(ctx.testFile); end
linkFile = regexprep(ctx.testFile, '\.mldatx$', '~mldatx.slmx');
if isfile(linkFile), delete(linkFile); end

tf = sltest.testmanager.TestFile(char(ctx.testFile));
cleanup = onCleanup(@() sltest.testmanager.close);
reqSet = slreq.load(char(ctx.requirementSetPath));

tests = ctx.tests;
requirementIds = unique(string({tests.requirementId}), "stable");
defaultSuite = tf.getTestSuites;
defaultSuite = defaultSuite(1);
rows = struct('testId', {}, 'requirementId', {}, 'suite', {}, 'scenario', {}, 'testLine', {}, ...
    'stopTime', {}, 'expected', {}, 'linked', {});

for q = 1:numel(requirementIds)
    reqId = requirementIds(q);
    if q == 1
        suite = defaultSuite;
        suite.Name = char(reqId);
    else
        suite = tf.createTestSuite(char(reqId));
    end
    suite.Description = char("Tests verifying " + reqId + ".");
    req = find(reqSet, "Type", "Requirement", "Id", char(reqId));
    if isempty(req)
        error("RASP:Stage9:RequirementMissing", "Requirement %s not found in the requirement set.", reqId);
    end
    defaults = suite.getTestCases;
    for d = 1:numel(defaults), defaults(d).remove(); end

    for i = find(string({tests.requirementId}) == reqId)
        t = tests(i);
        scen = ctx.scenarios(string({ctx.scenarios.name}) == string(t.scenario));
        k = find(string(scen.testIds) == string(t.testId), 1);
        stopTime = scen.stopTime(k);
        tc = suite.createTestCase("simulation");
        tc.Name = char(t.testId);
        tc.Description = char(sprintf("Line %d (%s): %s", t.testLine, t.testType, t.description));
        tc.Tags = char(t.testType);
        tc.setProperty("Model", char(ctx.modelName), "HarnessName", char(ctx.harnessName), ...
            "HarnessOwner", char(ctx.modelName));
        tc.setProperty("OverrideStopTime", true, "StopTime", stopTime);
        input = tc.addInput(char(scen.inputFile));
        input.map('Mode', 3);
        if ~startsWith(string(input.MappingStatus), "Successfully")
            error("RASP:Stage9:MappingFailed", "Inputs of %s are not mapped: %s", t.testId, input.MappingStatus);
        end
        criteria = tc.getCustomCriteria;
        criteria.Enabled = true;
        criteria.Callback = char(expected_callback(t, stopTime));
        slreq.createLink(tc, req);
        rows(end + 1) = struct('testId', string(t.testId), 'requirementId', reqId, 'suite', reqId, ...
            'scenario', string(t.scenario), 'testLine', t.testLine, 'stopTime', stopTime, ...
            'expected', t.expectedOutputs, 'linked', true); %#ok<AGROW>
    end
end
tf.saveToFile;
linkSets = slreq.find("Type", "LinkSet");
for k = 1:numel(linkSets)
    if endsWith(string(linkSets(k).Artifact), ".mldatx"), linkSets(k).save(); end
end
summary = struct('testFile', string(ctx.testFile), 'linkFile', string(linkFile), ...
    'suites', requirementIds, 'rows', rows);
end

function code = expected_callback(t, stopTime)
%EXPECTED_CALLBACK Build the self-contained custom criteria script for one test case.
names = string(fieldnames(t.expectedOutputs))';
lines = [ ...
    "% RASP generated. " + string(t.testId) + " (" + string(t.requirementId) + "), test line " + t.testLine + ".";
    "% Asserts the expected outputs on the last sample of the line; tolerance " + string(t.tolerance) + "."; ...
    "yout = test.sltest_simout.get('yout');"];
for n = names
    lines = [lines; ...
        "sig = yout.getElement('" + n + "').Values;"; ...
        "test.verifyEqual(sig.Time(end), " + sprintf("%.6f", stopTime) + ", 'AbsTol', 1e-9, 'Last sample time of " + string(t.testId) + "');"; ...
        "test.verifyEqual(double(sig.Data(end)), " + string(double(t.expectedOutputs.(n))) + ", 'AbsTol', " + ...
        string(double(t.tolerance)) + ", '" + n + " at the end of " + string(t.testId) + "');"]; %#ok<AGROW>
end
code = strjoin(lines, newline);
end
