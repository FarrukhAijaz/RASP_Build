classdef reference_input_sil_replayTest < matlab.unittest.TestCase
    %REFERENCE_INPUT_SIL_REPLAYTEST Eleven-cycle replay of an isolated existing pilot model.
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage10_model_in_the_loop_testing')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage12_software_in_the_loop_testing')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage6_autosar_configuration')));
        end
    end
    methods (Test, TestTags = {'Integration'})
        function copiedModelReplaysWithoutGlobalScopeWarnings(testCase)
            replay = replayPilot(testCase);
            testCase.verifyFalse(contains(replay.log, 'Variables specified on the SimulationInput object with global scope'));
            testCase.verifyFalse(contains(replay.log, 'existsInGlobalScope'));
            testCase.verifyEqual(replay.stopEvent, "ReachedStopTime");
            testCase.verifyEqual(replay.time, replay.expectedTime, 'AbsTol', 1e-9);
            testCase.verifyEqual(replay.actual, replay.expected, 'AbsTol', 0);
            testCase.verifyEqual(replay.savedHashAfter, replay.savedHashBefore);
            testCase.verifyEqual(replay.copyHashAfter, replay.savedHashBefore);
            testCase.verifyEqual(replay.outputNames, "IACCM_bDtcDrvrSelnInvld");
            testCase.verifySize(replay.actual, [11 1]);
        end
    end
end

function replay = replayPilot(testCase)
repo = fileparts(fileparts(mfilename('fullpath')));
manifest = jsondecode(fileread(fullfile(repo, 'artifacts', 'stage9', 'test_suite_manifest.json')));
modelFile = fullfile(repo, manifest.modelFile);
[modelFolder, modelName, extension] = fileparts(modelFile);
fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
copyFolder = fullfile(fixture.Folder, 'model');
copyfile(modelFolder, copyFolder);
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(copyFolder));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(repo, 'requirements')));
testCase.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fixture.Folder));
savedHashBefore = string(file_sha256(modelFile));
originalFileGen = Simulink.fileGenControl('getConfig');
cleanup = onCleanup(@() cleanupReplay(modelName, originalFileGen));
Simulink.fileGenControl('set', 'CacheFolder', fullfile(fixture.Folder, 'cache'), ...
    'CodeGenFolder', fullfile(fixture.Folder, 'code'), 'createDir', true);
load_system(fullfile(copyFolder, modelName + string(extension)));
profile = read_host_validation_profile(fullfile(repo, 'checks', 'sil', 'host_validation_profile.json'), ...
    string(computer('arch')), string(get_param(modelName, 'ProdHWDeviceType')));
loaded = load(fullfile(repo, manifest.inputFiles(1).file));
names = fieldnames(loaded);
dataset = loaded.(names{1});
stopTime = 0.1;
input = make_reference_simulation_input(modelName, dataset, stopTime, "Software-in-the-loop (SIL)");
input = input.setModelParameter('ProdHWDeviceType', char(profile.silHardware));
assert(isempty(input.Variables), 'RASP:TestInput', 'The replay input must not introduce global variables.');
log = filter_unrelated_plugin_warnings(evalc('output = sim(input);'));
mil = readtable(fullfile(repo, 'artifacts', 'stage10', 'simulation_log.csv'));
mil = mil(mil.time <= stopTime + 1e-9, :);
inputNames = string(dataset.getElementNames);
outputNames = setdiff(string(mil.Properties.VariableNames), ["time", "testLine", inputNames(:)'], 'stable');
actual = zeros(height(mil), numel(outputNames));
for k = 1:numel(outputNames)
    series = output.yout.getElement(char(outputNames(k))).Values;
    actual(:, k) = double(series.Data(:));
end
replay = struct('log', string(log), 'stopEvent', string(output.SimulationMetadata.ExecutionInfo.StopEvent), ...
    'time', series.Time(:), 'expectedTime', mil.time, 'actual', actual, ...
    'expected', mil{:, cellstr(outputNames)}, 'outputNames', outputNames, 'savedHashBefore', savedHashBefore, ...
    'savedHashAfter', string(file_sha256(modelFile)), ...
    'copyHashAfter', string(file_sha256(fullfile(copyFolder, modelName + string(extension)))));
end

function cleanupReplay(modelName, originalFileGen)
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
Simulink.fileGenControl('setConfig', 'config', originalFileGen);
end
