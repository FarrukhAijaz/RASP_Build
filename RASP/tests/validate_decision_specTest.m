classdef validate_decision_specTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
        end
    end
    methods (Test)
        function acceptsSourceBackedSpecification(testCase)
            testCase.verifyWarningFree(@() validate_decision_spec(loadSpec()));
        end
        function rejectsChangedInterface(testCase)
            spec = loadSpec();
            spec.inputs = spec.inputs([2 1 3:end]);
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecInterface');
        end
        function rejectsMissingRequirementMapping(testCase)
            spec = loadSpec();
            spec.transitions(1).requirementId = spec.transitions(2).requirementId;
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecTraceability');
        end
        function rejectsChangedSource(testCase)
            spec = loadSpec();
            spec.requirements(1).sourceExcerpt = 'Changed source';
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecSource');
        end
        function rejectsRemovedGuardCondition(testCase)
            spec = loadSpec();
            spec.transitions(end).guard = spec.transitions(end).guard.args(1);
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecSourceMapping');
        end
        function rejectsChangedBoundary(testCase)
            spec = loadSpec();
            spec.transitions(3).guard.args(2).op = 'ge';
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecSourceMapping');
        end
        function rejectsUnsupportedOperator(testCase)
            spec = loadSpec();
            spec.transitions(1).guard.op = 'system';
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecASTOperator');
        end
        function rejectsUnknownInput(testCase)
            spec = loadSpec();
            spec.transitions(6).guard.args{1}.name = 'UnknownInput';
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecASTName');
        end
        function rejectsNonOffInitialization(testCase)
            spec = loadSpec();
            spec.initializations(1).value = 'IACCM_stIACCModErr_C';
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecInitialization');
        end
        function rejectsUnwidenedSpeedArithmetic(testCase)
            spec = loadSpec();
            spec.formulas(1).expr.args(1).args{1} = ...
                struct('op', 'input', 'name', 'IP_vCrsCtrlSetSpd');
            testCase.verifyError(@() validate_decision_spec(spec), 'RASP:DecisionSpecASTType');
        end
    end
end

function spec = loadSpec()
folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
    'pipeline', 'benchmarks', 'dcsn_mkng_iaccm');
spec = jsondecode(fileread(fullfile(folder, 'decision_model_spec.json')));
end
