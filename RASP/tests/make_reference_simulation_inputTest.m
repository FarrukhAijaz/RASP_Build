classdef make_reference_simulation_inputTest < matlab.unittest.TestCase
    %MAKE_REFERENCE_SIMULATION_INPUTTEST Direct Dataset input without global variables.
    properties (TestParameter)
        invalidStop = struct('negative', -1, 'infinite', Inf, 'nan', NaN, 'vector', [0 1]);
    end
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage10_model_in_the_loop_testing')));
        end
    end
    methods (Test)
        function datasetDoesNotCreateGlobalVariables(testCase)
            dataset = inputDataset();
            input = make_reference_simulation_input('fixture_model', dataset, 0.02, "");
            testCase.verifyEqual(input.ExternalInput, dataset);
            testCase.verifyEmpty(input.Variables);
            testCase.verifyEqual(string(input.ModelName), "fixture_model");
        end
        function recordingAndStopTimeAreRetained(testCase)
            input = make_reference_simulation_input('fixture_model', inputDataset(), 0.02, "");
            testCase.verifyEqual(string(input.getModelParameter('StopTime')), "0.020000");
            testCase.verifyEqual(string(input.getModelParameter('SaveOutput')), "on");
            testCase.verifyEqual(string(input.getModelParameter('OutputSaveName')), "yout");
            testCase.verifyEqual(string(input.getModelParameter('SaveFormat')), "Dataset");
            testCase.verifyFalse(any(string({input.ModelParameters.Name}) == "SimulationMode"));
        end
        function explicitSilModeIsRetained(testCase)
            input = make_reference_simulation_input('fixture_model', inputDataset(), 0, "Software-in-the-loop (SIL)");
            testCase.verifyEqual(string(input.getModelParameter('SimulationMode')), "Software-in-the-loop (SIL)");
            testCase.verifyEqual(string(input.getModelParameter('StopTime')), "0.000000");
        end
        function emptyDatasetFails(testCase)
            testCase.verifyError(@() make_reference_simulation_input('fixture_model', ...
                Simulink.SimulationData.Dataset, 0, ""), 'RASP:ReferenceInput');
        end
        function nonDatasetFails(testCase)
            testCase.verifyError(@() make_reference_simulation_input('fixture_model', [], 0, ""), 'RASP:ReferenceInput');
        end
        function invalidStopTimeFails(testCase, invalidStop)
            testCase.verifyError(@() make_reference_simulation_input('fixture_model', inputDataset(), invalidStop, ""), ...
                stopTimeErrorId(invalidStop));
        end
    end
end

function dataset = inputDataset()
dataset = Simulink.SimulationData.Dataset;
dataset = dataset.addElement(timeseries(uint8([0; 1; 1]), [0; 0.01; 0.02]), 'input');
end

function id = stopTimeErrorId(value)
if ~isscalar(value)
    id = 'MATLAB:expectedScalar';
elseif ~isfinite(value)
    id = 'MATLAB:expectedFinite';
else
    id = 'MATLAB:expectedNonnegative';
end
end
