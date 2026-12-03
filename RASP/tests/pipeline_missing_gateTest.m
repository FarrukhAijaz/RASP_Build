classdef pipeline_missing_gateTest < matlab.unittest.TestCase
    %PIPELINE_MISSING_GATETEST Reporting helpers remain available on early gate failures.
    properties (TestParameter)
        stage = struct( ...
            'advisor', struct('id', 7, 'folder', 'stage7_model_advisor_checks', 'script', 'run_model_advisor_checks.m', 'errorId', "RASP:Stage7Failed"), ...
            'inputs', struct('id', 8, 'folder', 'stage8_test_input_validation', 'script', 'run_test_input_validation.m', 'errorId', "RASP:Stage8Failed"), ...
            'suite', struct('id', 9, 'folder', 'stage9_test_suite_and_harness', 'script', 'run_test_suite_creation.m', 'errorId', "RASP:Stage9Failed"), ...
            'mil', struct('id', 10, 'folder', 'stage10_model_in_the_loop_testing', 'script', 'run_mil_testing.m', 'errorId', ""), ...
            'code', struct('id', 11, 'folder', 'stage11_autosar_c_code_generation', 'script', 'run_code_generation.m', 'errorId', ""));
    end
    methods (Test)
        function missingPredecessorPersistsFailedGate(testCase, stage)
            repo = makeFixture(testCase, stage);
            originalPath = path;
            caught = executeFixture(fullfile(repo, 'pipeline', stage.folder, stage.script));
            status = jsondecode(fileread(fullfile(repo, 'artifacts', "stage" + stage.id, "stage" + stage.id + "_status.json")));
            testCase.verifyEqual(caught, stage.errorId);
            testCase.verifyEqual(string(status.status), "FAILED");
            testCase.verifyNotEmpty(status.errors);
            testCase.verifyEqual(string(status.nextStage), "");
            testCase.verifyEqual(path, originalPath);
        end
        function singletonCodeLimitationIsSerializedAsArray(testCase)
            codeStage = struct('id', 11, 'folder', 'stage11_autosar_c_code_generation', 'script', 'run_code_generation.m');
            repo = makeFixture(testCase, codeStage);
            executeFixture(fullfile(repo, 'pipeline', codeStage.folder, codeStage.script));
            status = jsondecode(fileread(fullfile(repo, 'artifacts', 'stage11', 'stage11_status.json')));
            testCase.verifyClass(status.limitations, 'cell');
            testCase.verifyNumElements(status.limitations, 1);
            testCase.verifyNumElements(status.information, 3);
            testCase.verifyNumElements(status.warnings, 2);
            testCase.verifyTrue(contains(string(status.limitations{1}), 'stub BSW'));
        end
    end
end

function repo = makeFixture(testCase, stage)
source = fileparts(fileparts(mfilename('fullpath')));
fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
repo = fixture.Folder;
mkdir(fullfile(repo, 'pipeline'));
copyfile(fullfile(source, 'pipeline', stage.folder), fullfile(repo, 'pipeline', stage.folder));
copyfile(fullfile(source, 'pipeline', 'stage6_autosar_configuration'), fullfile(repo, 'pipeline', 'stage6_autosar_configuration'));
for folder = ["stage5_traceability_validation", "stage8_test_input_validation"]
    target = fullfile(repo, 'pipeline', folder);
    if ~isfolder(target), mkdir(target); end
end
copyfile(fullfile(source, 'checks'), fullfile(repo, 'checks'));
copyfile(fullfile(source, 'pipeline', 'pipeline_config.json'), fullfile(repo, 'pipeline', 'pipeline_config.json'));
mkdir(fullfile(repo, 'logs'));
end

function caught = executeFixture(script)
caught = "";
try
    run(script);
catch err
    caught = string(err.identifier);
end
end
