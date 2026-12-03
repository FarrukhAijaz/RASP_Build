classdef make_decision_simulation_inputTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
        end
    end

    methods (Test)
        function preservesTimesAndTypes(testCase)
            interface = decision_benchmark_interface();
            scenario = makeScenario(interface);
            input = make_decision_simulation_input("CandidateModel", scenario);
            dataset = input.ExternalInput;
            testCase.verifyEqual(dataset.numElements, 18);
            for p = 1:18
                ts = dataset{p};
                testCase.verifyClass(ts.Data, matlabClass(interface.inputTypes(p)));
                testCase.verifyEqual(ts.Time, scenario.time);
                testCase.verifyEqual(ts.Name, char(interface.inputNames(p)));
                testCase.verifyEqual(ts.DataInfo.Interpolation.Name, 'zoh');
            end
            testCase.verifyEqual(input.getModelParameter('StopTime'), '0.02');
        end

        function rejectsWrongInputCount(testCase)
            scenario = makeScenario(decision_benchmark_interface());
            scenario.inputs(end) = [];
            testCase.verifyError(@() make_decision_simulation_input("M", scenario), ...
                'RASP:DecisionBenchmark:Scenario');
        end

        function rejectsWrongType(testCase)
            scenario = makeScenario(decision_benchmark_interface());
            scenario.inputs{1} = double(scenario.inputs{1});
            testCase.verifyError(@() make_decision_simulation_input("M", scenario), ...
                'RASP:DecisionBenchmark:Scenario');
        end

        function rejectsOffGridTime(testCase)
            scenario = makeScenario(decision_benchmark_interface());
            scenario.time = [0; 0.01; 0.025];
            testCase.verifyError(@() make_decision_simulation_input("M", scenario), ...
                'RASP:DecisionBenchmark:Scenario');
        end

        function rejectsNonFiniteInput(testCase)
            scenario = makeScenario(decision_benchmark_interface());
            scenario.inputs{6}(2) = single(NaN);
            testCase.verifyError(@() make_decision_simulation_input("M", scenario), ...
                'RASP:DecisionBenchmark:Scenario');
        end

        function rejectsBadTime(testCase)
            scenario = makeScenario(decision_benchmark_interface());
            scenario.time = [0.01; 0.02; 0.03];
            testCase.verifyError(@() make_decision_simulation_input("M", scenario), ...
                'RASP:DecisionBenchmark:Scenario');
        end
    end
end

function scenario = makeScenario(interface)
scenario.time = [0; 0.01; 0.02];
scenario.inputs = cell(1, 18);
for p = 1:18
    scenario.inputs{p} = cast(zeros(3, 1), matlabClass(interface.inputTypes(p)));
end
end

function name = matlabClass(simulinkType)
name = char(simulinkType);
if name == "boolean"
    name = 'logical';
end
end
