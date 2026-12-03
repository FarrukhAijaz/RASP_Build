classdef read_decision_frozen_trajectoriesTest < matlab.unittest.TestCase
    properties
        FreezeDirectory
        Cases
    end
    methods (TestClassSetup)
        function readFrozenCases(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
            testCase.FreezeDirectory = fullfile(repo, 'artifacts', 'benchmarks', ...
                'dcsn_mkng_iaccm', 'freeze_graphical_v3');
            testCase.Cases = read_decision_frozen_trajectories(testCase.FreezeDirectory);
        end
    end
    methods (Test)
        function preservesNativeTypesAndStepTick(testCase)
            scenario = testCase.Cases(4);
            testCase.verifyClass(scenario.inputs{6}, 'single');
            testCase.verifyEqual(scenario.inputs{6}, single([21;21;21;20.8;20.8;20.8]));
            testCase.verifyClass(scenario.inputs{8}, 'logical');
            testCase.verifyEqual(scenario.inputs{8}, logical([1;1;1;0;0;0]));
            input = make_decision_simulation_input('OwnedFixture', scenario);
            testCase.verifyEqual(input.ExternalInput{6}.Time, scenario.time, 'AbsTol', 1e-12);
            testCase.verifyEqual(input.ExternalInput{6}.DataInfo.Interpolation.Name, 'zoh');
        end
        function rejectsChangedFrozenFile(testCase)
            directory = ownedFixtureDirectory();
            testCase.addTeardown(@() rmdir(directory, 's'));
            manifest.files = struct('path', 'changed.txt', 'sha256', 'not-the-source-hash');
            write_decision_native_json(fullfile(directory, 'freeze_manifest.json'), manifest);
            writeOwnedText(fullfile(directory, 'changed.txt'), 'changed');
            testCase.verifyError(@() read_decision_frozen_trajectories(directory), ...
                'RASP:DecisionNative:Freeze');
        end
        function rejectsChangedPreparedModelBeforeLoading(testCase)
            directory = ownedFixtureDirectory();
            testCase.addTeardown(@() rmdir(directory, 's'));
            modelFile = fullfile(directory, 'owned_fake.slx');
            writeOwnedText(modelFile, 'changed bytes, not a model');
            preparation.modelFile = modelFile;
            preparation.modelSha256 = 'previous-source-hash';
            preparationFile = fullfile(directory, 'preparation.json');
            write_decision_native_json(preparationFile, preparation);
            testCase.verifyError(@() run_decision_native_trajectories( ...
                preparationFile, fullfile(directory, 'results')), 'RASP:DecisionNative:Integrity');
            testCase.verifyFalse(bdIsLoaded('owned_fake'));
            testCase.verifyFalse(isfolder(fullfile(directory, 'results')));
        end
    end
end

function directory = ownedFixtureDirectory()
directory = fullfile(fileparts(mfilename('fullpath')), ...
    "decision_fixture_" + string(java.util.UUID.randomUUID()));
mkdir(directory);
end

function writeOwnedText(file, text)
fid = fopen(file, 'w');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s', text);
end
