classdef read_decision_workbookTest < matlab.unittest.TestCase
    %READ_DECISION_WORKBOOKTEST Hash binding, schema, typing and timing gates.
    properties
        Workbook
    end
    properties (TestParameter)
        invalidCell = struct('blank', {{'E9', ''}}, ...
            'boolean', {{'L9', 2}}, 'negative', {{'E9', -1}}, ...
            'fraction', {{'E9', 1.5}}, 'overflow', {{'E9', 256}});
    end
    methods (TestMethodSetup)
        function prepareWorkbook(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'pipeline', 'benchmarks', 'dcsn_mkng_iaccm')));
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            testCase.Workbook = fullfile(folder, 'fixture.xlsx');
            contract = decision_benchmark_interface();
            header = cell(10, 23);
            header(1, 1:5) = {'Test Line', 'Trace', 'Repeat', 'Notes', 'Inputs'};
            header{1, 23} = 'Expected Outputs';
            header(2, :) = cellstr(["Test Line", "Trace", "Repeat", "Notes", ...
                contract.inputNames, contract.outputName]);
            header(3:8, 1) = cellstr(["Type"; "Source"; "PortIndex"; ...
                "Interpolation"; "Unit"; "Reserved"]);
            header(3, 5:23) = repmat({'Inherit: auto'}, 1, 19);
            header(4, 5:23) = cellstr([repmat("Input", 1, 18), "Expected Output"]);
            header(5, 5:23) = num2cell([1:18, 1]);
            header(6, 5:23) = repmat({'zoh'}, 1, 19);
            header(9:10, 1) = {1; 2};
            header(9:10, 2) = {'INIT'; 'INIT'};
            header(9:10, 3) = {1; 1};
            header(9:10, 5:23) = num2cell(zeros(2, 19));
            for sheet = 1:6
                writecell(header, testCase.Workbook, 'Sheet', "Scenario_" + sheet);
            end
        end
    end
    methods (Test)
        function preservesTypedInputsAndIndependentTimes(testCase)
            wb = read_decision_workbook(testCase.Workbook, workbookHash(testCase.Workbook));
            testCase.verifyNumElements(wb.scenarios, 6);
            testCase.verifyClass(wb.scenarios(1).inputs{1}, 'uint8');
            testCase.verifyClass(wb.scenarios(1).inputs{8}, 'logical');
            testCase.verifyClass(wb.scenarios(1).inputs{6}, 'single');
            testCase.verifyEqual(wb.scenarios(6).time, [0; 0.01], 'AbsTol', 1e-12);
            testCase.verifyEqual(wb.scenarios(1).trace, ["INIT"; "INIT"]);
            testCase.verifyNotEqual(wb.scenarios(1).rowIds, wb.scenarios(2).rowIds);
        end
        function rejectsChangedSource(testCase)
            approved = workbookHash(testCase.Workbook);
            writecell({1}, testCase.Workbook, 'Sheet', 'Scenario_1', 'Range', 'E9');
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, approved), ...
                'RASP:DecisionWorkbook:Hash');
        end
        function rejectsUnapprovedHash(testCase)
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, ""), ...
                'RASP:DecisionWorkbook:Hash');
        end
        function rejectsReorderedOrDuplicateHeader(testCase)
            writecell({'IP_stACCDrvrSelnSts'}, testCase.Workbook, ...
                'Sheet', 'Scenario_1', 'Range', 'F2');
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, ...
                workbookHash(testCase.Workbook)), 'RASP:DecisionWorkbook:Header');
        end
        function rejectsInvalidInput(testCase, invalidCell)
            writecell(invalidCell(2), testCase.Workbook, 'Sheet', 'Scenario_1', ...
                'Range', invalidCell{1});
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, ...
                workbookHash(testCase.Workbook)), invalidInputError(invalidCell{1}, invalidCell{2}));
        end
        function rejectsUnsupportedRepeat(testCase)
            writecell({2}, testCase.Workbook, 'Sheet', 'Scenario_1', 'Range', 'C9');
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, ...
                workbookHash(testCase.Workbook)), 'RASP:DecisionWorkbook:Timing');
        end
        function rejectsInterpolationChange(testCase)
            writecell({'linear'}, testCase.Workbook, 'Sheet', 'Scenario_1', 'Range', 'E6');
            testCase.verifyError(@() read_decision_workbook(testCase.Workbook, ...
                workbookHash(testCase.Workbook)), 'RASP:DecisionWorkbook:Timing');
        end
    end
end

function hash = workbookHash(file)
[fid, message] = fopen(file, 'rb');
assert(fid >= 0, 'RASP:DecisionWorkbookTest:File', '%s', message);
cleanup = onCleanup(@() fclose(fid));
bytes = fread(fid, Inf, '*uint8');
clear cleanup;
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(bytes);
hash = string(lower(reshape(dec2hex(typecast(digest.digest(), 'uint8'), 2).', 1, [])));
end

function identifier = invalidInputError(~, value)
identifier = 'RASP:DecisionWorkbook:Type';
if isempty(value)
    identifier = 'RASP:DecisionWorkbook:Data';
end
end
