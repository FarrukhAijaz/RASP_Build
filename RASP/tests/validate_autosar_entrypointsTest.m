classdef validate_autosar_entrypointsTest < matlab.unittest.TestCase
    %VALIDATE_AUTOSAR_ENTRYPOINTSTEST Runnable symbols and event regression tests.

    properties
        Spec
        Summary
        Folder
    end

    methods (TestMethodSetup)
        function prepareARXML(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage6_autosar_configuration')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage11_autosar_c_code_generation')));
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(fixture.Folder);
            testCase.Spec = jsondecode(fileread(fullfile(repo, 'autosar', 'mappings', 'autosar_spec.json')));
            text = strjoin({
                '<AUTOSAR xmlns="http://autosar.org/schema/r4.0" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://autosar.org/schema/r4.0 AUTOSAR_00051.xsd">'
                '<AR-PACKAGES><AR-PACKAGE><SHORT-NAME>Components</SHORT-NAME><ELEMENTS>'
                '<APPLICATION-SW-COMPONENT-TYPE><SHORT-NAME>COMP_TOKEN</SHORT-NAME><INTERNAL-BEHAVIORS>'
                '<SWC-INTERNAL-BEHAVIOR><SHORT-NAME>COMP_TOKEN_IB</SHORT-NAME><EVENTS>'
                '<INIT-EVENT><SHORT-NAME>INIT_EVENT</SHORT-NAME><START-ON-EVENT-REF DEST="RUNNABLE-ENTITY">/Components/COMP_TOKEN/COMP_TOKEN_IB/INIT</START-ON-EVENT-REF></INIT-EVENT>'
                '<TIMING-EVENT><SHORT-NAME>STEP_EVENT</SHORT-NAME><START-ON-EVENT-REF DEST="RUNNABLE-ENTITY">/Components/COMP_TOKEN/COMP_TOKEN_IB/STEP</START-ON-EVENT-REF><PERIOD>0.01</PERIOD></TIMING-EVENT>'
                '</EVENTS><RUNNABLES>'
                '<RUNNABLE-ENTITY><SHORT-NAME>INIT</SHORT-NAME><SYMBOL>INIT</SYMBOL></RUNNABLE-ENTITY>'
                '<RUNNABLE-ENTITY><SHORT-NAME>STEP</SHORT-NAME><SYMBOL>STEP</SYMBOL></RUNNABLE-ENTITY>'
                '</RUNNABLES></SWC-INTERNAL-BEHAVIOR></INTERNAL-BEHAVIORS></APPLICATION-SW-COMPONENT-TYPE>'
                '</ELEMENTS></AR-PACKAGE></AR-PACKAGES></AUTOSAR>'
                }, newline);
            text = replace(text, ["INIT_EVENT", "STEP_EVENT", "COMP_TOKEN", ">INIT<", "/INIT<", ">STEP<", "/STEP<"], ...
                [string(testCase.Spec.initEvent.name), string(testCase.Spec.timingEvent.name), ...
                string(testCase.Spec.component.name), ">" + string(testCase.Spec.runnables.initialize) + "<", ...
                "/" + string(testCase.Spec.runnables.initialize) + "<", ">" + string(testCase.Spec.runnables.periodic) + "<", ...
                "/" + string(testCase.Spec.runnables.periodic) + "<"]);
            file = fullfile(testCase.Folder, 'component.arxml');
            fid = fopen(file, 'w');
            cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
            fwrite(fid, text);
            clear cleanup;
            testCase.Summary = read_arxml_summary(testCase.Folder, "component.arxml");
        end
    end

    methods (Test)
        function validSymbolsAndTriggers(testCase)
            testCase.verifyEmpty(testCase.Summary.badFiles);
            testCase.verifyEqual(testCase.Summary.initEvents.name, string(testCase.Spec.initEvent.name));
            testCase.verifyEqual(testCase.Summary.timingEvents.period, 0.01, 'AbsTol', 1e-12);
            testCase.verifyEmpty(validate_autosar_entrypoints(testCase.Summary, testCase.Spec));
        end

        function missingInitEvent(testCase)
            summary = testCase.Summary;
            summary.initEvents = summary.initEvents([]);
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function duplicateInitEvent(testCase)
            summary = testCase.Summary;
            summary.initEvents = [summary.initEvents, summary.initEvents];
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function wrongInitTarget(testCase)
            summary = testCase.Summary;
            summary.initEvents.runnable = summary.timingEvents.runnable;
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function foreignTimingTarget(testCase)
            summary = testCase.Summary;
            summary.timingEvents.runnable = "/OtherComponent/" + string(testCase.Spec.runnables.periodic);
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function wrongSymbol(testCase)
            summary = testCase.Summary;
            summary.runnableSymbols(1).symbol = "wrong_function";
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function missingRunnable(testCase)
            summary = testCase.Summary;
            summary.runnableSymbols(1) = [];
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function invalidTimingPeriod(testCase)
            summary = testCase.Summary;
            summary.timingEvents.period = NaN;
            testCase.verifyNotEmpty(validate_autosar_entrypoints(summary, testCase.Spec));
        end

        function wrongDeclaredTrigger(testCase)
            spec = testCase.Spec;
            spec.initEvent.triggers = 'periodic';
            testCase.verifyNotEmpty(validate_autosar_entrypoints(testCase.Summary, spec));
        end

        function codegenAcceptsValidEvents(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            [checks, ~] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-04").outcome, "passed");
            testCase.verifyEqual(checks(string({checks.id}) == "C11-05").outcome, "passed");
        end

        function codegenIgnoresUnusedPluginDiagnostics(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            noise = "Warning: Failed to register requirement link type ""codebeamer_rmi""." + newline ...
                + "Error message: Unable to resolve the name 'linktypes.codebeamer_rmi'." + newline;
            input.gen.validateOutput = noise;
            input.gen.buildOutput = noise;
            [checks, ~] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-01").outcome, "passed");
            testCase.verifyEqual(checks(string({checks.id}) == "C11-02").warnings, 0);
        end

        function codegenPreservesModelWarningContainingPluginName(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            input.gen.buildOutput = "Warning: Model codebeamer_input has an unmapped port." + newline;
            [checks, findings] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-02").warnings, 1);
            testCase.verifyTrue(any(contains(string({findings.message}), "unmapped port")));
        end

        function codegenPreservesRealValidationError(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            input.gen.validateOutput = "Error: required model link codebeamer_rmi is broken.";
            [checks, ~] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-01").outcome, "failed");
        end

        function codegenRejectsMissingInitEvent(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            input.arxmlSummary.initEvents = input.arxmlSummary.initEvents([]);
            [checks, ~] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-04").outcome, "failed");
            testCase.verifyEqual(checks(string({checks.id}) == "C11-05").outcome, "failed");
        end

        function codegenRejectsChangedReference(testCase)
            input = codegenInput(testCase.Folder, testCase.Summary, testCase.Spec);
            input.referenceSummary.initEvents.runnable = "/Wrong/Init";
            [checks, ~] = evaluate_code_generation(input);
            testCase.verifyEqual(checks(string({checks.id}) == "C11-05").outcome, "failed");
        end
    end
end

function input = codegenInput(folder, summary, spec)
input = struct('genDir', folder, 'arxmlSummary', summary, 'referenceSummary', summary, ...
    'spec', spec, 'requirementIds', strings(0), 'modelHashBefore', "same", 'modelHashAfter', "same");
input.arxmlSummary.receiverPorts = string({spec.inports.port});
input.arxmlSummary.senderPorts = string({spec.outports.port});
input.referenceSummary = input.arxmlSummary;
settings = struct('SystemTargetFile', "autosar.tlc", 'AutosarSchemaVersion', string(spec.schemaVersion), ...
    'TargetLang', "C", 'SolverType', "Fixed-step", 'FixedStep', string(spec.baseStepSeconds), 'SupportNonFinite', "off");
input.gen = struct('modelName', string(spec.component.name), 'settings', settings, ...
    'validateOutput', "", 'buildError', "", 'buildOutput', "");
input.analysis = struct('compile', [], 'polyspaceLicensed', false, ...
    'tidy', struct('available', true, 'findings', [], 'exitCode', 0, 'output', ""));
end
