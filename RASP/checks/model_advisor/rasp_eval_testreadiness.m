function findings = rasp_eval_testreadiness(ctx, checkId)
%RASP_EVAL_TESTREADINESS Checks that the model can be exercised by the planned tests.
modelName = ctx.modelName;
switch checkId
    case 'rasp.test.interface_testable'
        problems = strings(1, 0);
        allowed = ["uint8", "uint16", "uint32", "int8", "int16", "int32", "boolean"];
        for row = ctx.compiled(:)'
            isRootPort = any(row.blockType == ["Inport", "Outport"]) && count(row.path, "/") == 1;
            if ~isRootPort, continue; end
            types = [row.outTypes, row.inTypes];
            if ~all(ismember(types, allowed))
                problems(end + 1) = sprintf('Root port %s has type %s, which a test workbook column cannot drive or check.', row.path, strjoin(types, ", ")); %#ok<AGROW>
            end
            if any(row.outWidths > 1)
                problems(end + 1) = sprintf('Root port %s is not scalar.', row.path); %#ok<AGROW>
            end
        end
        dd = Simulink.data.dictionary.open(fullfile(fileparts(ctx.modelFile), char(ctx.manifest.dataDictionary)));
        ddCleanup = onCleanup(@() close(dd));
        section = getSection(dd, 'Design Data');
        for p = ctx.spec.calibrationParameters(:)'
            if isempty(find(section, 'Name', char(p.name))) %#ok<EFIND>
                problems(end + 1) = "Calibration parameter " + string(p.name) + " is not in the data dictionary, so tests cannot override it."; %#ok<AGROW>
            end
        end
        findings = rasp_findings_from_problems(problems, ...
            'All root ports are scalar integer or boolean signals and all calibration parameters are available for tests.', ...
            'Keep the model interface to scalar integer or boolean ports and keep tunable values in the data dictionary.');
    case 'rasp.test.planned_tests'
        if ~isfile(ctx.testWorkbook)
            findings = rasp_finding("warning", "The test workbook tests/test_cases.xlsx does not exist yet; it is supplied before Stage 8.", ...
                'Provide tests/test_cases.xlsx before running Stage 8.');
        else
            findings = rasp_finding("info", "The test workbook tests/test_cases.xlsx exists; Stage 8 validates its content.");
        end
    otherwise
        error('RASP:UnknownCheck', 'Unknown check %s.', checkId);
end
end
