classdef evaluate_sil_resultsTest < matlab.unittest.TestCase
    %EVALUATE_SIL_RESULTSTEST Host declarations never waive native failures.
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage12_software_in_the_loop_testing')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage6_autosar_configuration')));
        end
    end
    methods (Test)
        function declaredOverrideDoesNotWarn(testCase)
            [results, checks, findings, requirements] = evaluate_sil_results(validInput());
            testCase.verifyEmpty(findings);
            testCase.verifyEqual(checks(1).outcome, "pass");
            testCase.verifyEqual(results.outcome, "Passed");
            testCase.verifyEqual(requirements.status, "Verified");
        end
        function undeclaredOverrideRemainsWarning(testCase)
            input = validInput();
            input.config.hostProfileDeclared = false;
            [~, checks, findings] = evaluate_sil_results(input);
            testCase.verifyEqual(checks(1).warnings, 2);
            testCase.verifyEqual(checks(1).outcome, "warning");
            testCase.verifyEqual(string([findings.location]), ["host profile", "ProdHWDeviceType"]);
        end
        function historicalConfigRemainsWarning(testCase)
            input = validInput();
            input.config = rmfield(input.config, 'hostProfileDeclared');
            [~, checks] = evaluate_sil_results(input);
            testCase.verifyEqual(checks(1).warnings, 2);
        end
        function missingProfileWithoutOverrideStillWarns(testCase)
            input = validInput();
            input.config.hostProfileDeclared = false;
            input.config.hardwareOverridden = false;
            [~, checks] = evaluate_sil_results(input);
            testCase.verifyEqual(checks(1).warnings, 1);
        end
        function declaredProfileDoesNotHideSolverFailure(testCase)
            input = validInput();
            input.config.solverType = "Variable-step";
            [~, checks, findings] = evaluate_sil_results(input);
            testCase.verifyEqual(checks(1).outcome, "fail");
            testCase.verifyEqual(checks(1).errors, 1);
            testCase.verifyEqual(findings.severity, "error");
        end
        function outputWriterPersistsDistinctCategories(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            out = writerOutput();
            write_stage12_outputs(fixture.Folder, out);
            status = jsondecode(fileread(fullfile(fixture.Folder, 'artifacts', 'stage12', 'stage12_status.json')));
            report = string(fileread(fullfile(fixture.Folder, 'reports', 'stage12_sil_report.md')));
            testCase.verifyEqual(string(status.status), "PASSED");
            testCase.verifyEmpty(status.warnings);
            testCase.verifyNotEmpty(status.information);
            testCase.verifyNotEmpty(status.limitations);
            testCase.verifyTrue(contains(report, '## Operating Information'));
            testCase.verifyTrue(contains(report, '## Delivery Limitations'));
            testCase.verifyTrue(contains(report, 'not production ECU'));
        end
    end
end

function input = validInput()
config = struct('hostProfileDeclared', true, 'hostProfileId', "fixture", ...
    'solverType', "Fixed-step", 'allCasesSil', true, 'silBuildFound', true, ...
    'caseModes', "Software-in-the-Loop (SIL)", 'hardwareOverridden', true, ...
    'savedHardware', "Intel->x86-64 (Windows64)", 'silHardware', "Intel->x86-64 (Linux 64)", ...
    'solver', "FixedStepDiscrete", 'fixedStep', "0.01", 'release', "2024b", 'harness', "DtcHarness", 'scope', "ALL");
test = struct('testId', "TC-1", 'requirementId', "REQ-1", 'testLine', 1, 'testType', "functional");
tm = struct('outcome', "Passed", 'suite', "REQ-1", 'duration', 0, 'requirements', "REQ-1", 'diagnostics', strings(0));
ref = struct('rows', struct('testId', "TC-1", 'expected', "output=0", 'actual', "output=0", 'match', true), ...
    'stopEvent', "ReachedStopTime", 'loggedCycles', 1, 'cycles', 1);
hashes = struct();
for key = ["model", "test", "harness", "mat", "milLog"]
    hashes.(key + "Before") = "same";
    hashes.(key + "After") = "same";
end
signal = struct('status', "EQUIVALENT", 'name', "output", 'kind', "integer", ...
    'cycles', 1, 'differingCycles', 0, 'maxAbsDiff', 0, 'tolerance', 0);
comparison = struct('problems', strings(0), 'signals', signal, 'milCycles', 1, 'silCycles', 1, 'cycles', table());
input = struct('tests', test, 'byId', containers.Map({'TC-1'}, {tm}), 'selectedIds', "TC-1", ...
    'ref', ref, 'scope', "ALL", 'hashes', hashes, 'config', config, 'comparison', comparison, ...
    'codeRows', struct('status', "IDENTICAL", 'file', "fixture.c", 'detail', "Fixture identical"));
end

function out = writerOutput()
input = validInput();
[results, checks, findings, requirements] = evaluate_sil_results(input);
out = struct('runId', "FIXTURE", 'generatedAt', "2026-11-04T00:00:00", 'modelFile', "fixture.slx", ...
    'modelFileSha256', "fixture", 'testFile', "fixture.mldatx", 'resultsFile', "", 'logFile', "fixture.log", ...
    'config', input.config, 'runSummary', struct('outcome', "Passed", 'duration', 0), 'results', results, ...
    'requirements', requirements, 'ref', [], 'comparison', input.comparison, 'codeRows', input.codeRows, ...
    'tolerances', struct('defaultAbsolute', 0, 'signals', []), 'buildLog', '', 'checks', checks, 'findings', findings, ...
    'errors', strings(0), 'warnings', strings(0));
out = finalize_sil_diagnostics(out);
out.metrics = struct('scope', 'ALL', 'testsTotal', 1, 'testsSelected', 1, 'passed', 1, 'failed', 0, ...
    'notSelected', 0, 'requirements', 1, 'requirementsVerified', 1, 'signalsCompared', 1, 'cyclesCompared', 1, ...
    'signalsDifferent', 0, 'checks', 11, 'errors', 0, 'warnings', 0);
end
