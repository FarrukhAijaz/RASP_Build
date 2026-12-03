classdef apply_decision_block_recipeTest < matlab.unittest.TestCase
    properties
        ModelName
    end
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
        end
    end
    methods (TestMethodSetup)
        function createOwnedModel(testCase)
            testCase.ModelName = "rasp_fixture_" + erase(string(java.util.UUID.randomUUID()), '-');
            new_system(testCase.ModelName);
            testCase.addTeardown(@() close_system(testCase.ModelName, 0));
        end
    end
    methods (Test)
        function appliesTypesAndConnectionsNatively(testCase)
            operations = {struct('op', 'add_block', 'type', 'Constant', ...
                'name', 'BooleanSource', 'ref', 'source', ...
                'params', struct('Value', 'true', 'OutDataTypeStr', 'boolean')), ...
                struct('op', 'add_block', 'type', 'Outport', 'name', 'overlap', ...
                'ref', 'output', 'params', struct('Port', '1', 'OutDataTypeStr', 'boolean')), ...
                struct('op', 'connect', 'target', '#source.y1 -> #output.u1')};
            apply_decision_block_recipe(testCase.ModelName, 'root', operations);
            testCase.verifyEqual(get_param(testCase.ModelName + "/BooleanSource", ...
                'OutDataTypeStr'), 'boolean');
            lines = get_param(testCase.ModelName + "/overlap", 'LineHandles');
            testCase.verifyGreaterThan(lines.Inport, 0);
        end
        function rejectsCodeBasedBlockKinds(testCase)
            operation = struct('op', 'add_block', 'type', 'MATLAB Function', ...
                'name', 'Forbidden', 'ref', 'bad');
            testCase.verifyError(@() apply_decision_block_recipe(testCase.ModelName, ...
                'root', {operation}), 'RASP:DecisionBuild:Type');
        end
        function rejectsOtherModelConfiguration(testCase)
            operation = struct('op', 'configure', 'target', 'config:UnrelatedModel', ...
                'params', struct('StopTime', '100'));
            testCase.verifyError(@() apply_decision_block_recipe(testCase.ModelName, ...
                'root', {operation}), 'RASP:DecisionBuild:Scope');
        end
        function rejectsArbitraryModelCallbacks(testCase)
            operation = struct('op', 'configure', 'target', char("config:" + testCase.ModelName), ...
                'params', struct('InitFcn', 'disp(''not permitted'')'));
            testCase.verifyError(@() apply_decision_block_recipe(testCase.ModelName, ...
                'root', {operation}), 'RASP:DecisionBuild:Parameter');
        end
        function rejectsDestructiveOperations(testCase)
            operation = struct('op', 'delete', 'target', 'blk_1');
            testCase.verifyError(@() apply_decision_block_recipe(testCase.ModelName, ...
                'root', {operation}), 'RASP:DecisionBuild:Operation');
        end
    end
end
