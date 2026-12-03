classdef generate_decision_algorithmTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
        end
    end

    methods (Test)
        function emitsApprovedSignature(testCase)
            source = generate_decision_algorithm(loadSpec());
            interface = decision_benchmark_interface();
            header = "function [mode, overlap] = decision_step(" + ...
                join(interface.inputNames, ", ") + ")";
            testCase.verifySubstring(source, char(header));
        end

        function initializesOffAndReturnsOnFirstCall(testCase)
            source = generate_decision_algorithm(loadSpec());
            testCase.verifySubstring(source, 'if isempty(current)');
            testCase.verifySubstring(source, 'overlap = false;');
            testCase.verifySubstring(source, 'IACCM_stIACCModOff_C = uint8(0);');
        end

        function holdsOnOverlapWithoutPriority(testCase)
            source = generate_decision_algorithm(loadSpec());
            testCase.verifySubstring(source, 'overlap = count > uint8(1);');
            testCase.verifySubstring(source, 'if count == uint8(1)');
            testCase.verifyEmpty(regexp(source, 'elseif|switch|break', 'once'));
        end

        function emitsEveryTransitionGuard(testCase)
            spec = loadSpec();
            source = generate_decision_algorithm(spec);
            guards = regexp(source, 'if previous == ', 'match');
            testCase.verifyNumElements(guards, numel(spec.transitions));
        end

        function widensIntegerArithmeticAndKeepsSingleFormulas(testCase)
            source = generate_decision_algorithm(loadSpec());
            testCase.verifySubstring(source, 'IACCM_vCrsCtrlSetSpdULKph = single(');
            testCase.verifySubstring(source, 'IACCM_vCrsCtrlSetSpdLLKph = single(');
            testCase.verifySubstring(source, 'single(IP_vCrsCtrlSetSpd)');
        end

        function emitsNoDynamicEvaluation(testCase)
            source = generate_decision_algorithm(loadSpec());
            testCase.verifyEmpty(regexp(source, '\<(eval|evalin|feval|assignin|system)\>', 'once'));
        end

        function rejectsUnsupportedOperator(testCase)
            spec = loadSpec();
            spec = withFirstGuard(spec, struct('op', 'system', 'args', {{}}));
            testCase.verifyError(@() generate_decision_algorithm(spec), 'RASP:DecisionSpecASTOperator');
        end

        function rejectsUnsafeIdentifier(testCase)
            spec = loadSpec();
            spec.constants(1).name = 'x; system(''id'')';
            testCase.verifyError(@() generate_decision_algorithm(spec), 'RASP:DecisionSpecIdentifier');
        end
    end
end

function spec = withFirstGuard(spec, guard)
items = spec.transitions;
if isstruct(items)
    items = num2cell(items);
end
items{1}.guard = guard;
spec.transitions = items;
end

function spec = loadSpec()
folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
    'pipeline', 'benchmarks', 'dcsn_mkng_iaccm');
spec = jsondecode(fileread(fullfile(folder, 'decision_model_spec.json')));
end
