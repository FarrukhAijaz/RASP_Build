classdef finalize_sil_diagnosticsTest < matlab.unittest.TestCase
    %FINALIZE_SIL_DIAGNOSTICSTEST Severity and persistent diagnostic categories.
    properties (TestParameter)
        severityCase = struct( ...
            'clean', struct('errors', strings(0), 'warnings', strings(0), 'status', "PASSED"), ...
            'warning', struct('errors', strings(0), 'warnings', "Model warning", 'status', "WARNING"), ...
            'error', struct('errors', "Build failed", 'warnings', strings(0), 'status', "FAILED"), ...
            'both', struct('errors', "Build failed", 'warnings', "Model warning", 'status', "FAILED"));
    end
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage6_autosar_configuration')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage12_software_in_the_loop_testing')));
        end
    end
    methods (Test)
        function severityPrecedence(testCase, severityCase)
            testCase.verifyEqual(diagnostic_status(severityCase.errors, severityCase.warnings), severityCase.status);
        end
        function informationAndLimitationsDoNotWarn(testCase)
            out = finalize_sil_diagnostics(emptyOutput());
            testCase.verifyEqual(out.status, "PASSED");
            testCase.verifyEmpty(out.warnings);
            testCase.verifyNotEmpty(out.information);
            testCase.verifyNotEmpty(out.limitations);
        end
        function explicitHostSelectionIsInformation(testCase)
            input = emptyOutput();
            input.config = struct('hostProfileDeclared', true, 'hostProfileId', "linux_x86_64_host_sil", ...
                'silHardware', "Intel->x86-64 (Linux 64)", 'savedHardware', "Intel->x86-64 (Windows64)");
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "PASSED");
            testCase.verifyTrue(any(contains(out.information, 'linux_x86_64_host_sil')));
            testCase.verifyTrue(any(contains(out.information, 'Windows64')));
        end
        function existingWarningsRemainStableAndUnique(testCase)
            input = emptyOutput();
            input.warnings = ["Unresolved debounce", "Missing coding standard", "Unresolved debounce"];
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "WARNING");
            testCase.verifyEqual(out.warnings, ["Unresolved debounce", "Missing coding standard"]);
        end
        function columnWarningsRemainSupported(testCase)
            input = emptyOutput();
            input.warnings = ["First"; "Second"];
            input.buildLog = 'Warning: Model issue';
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.warnings(:), ["First"; "Second"; "SIL runtime: Model issue"]);
        end
        function runtimeScopeWarningIsNotSuppressed(testCase)
            input = emptyOutput();
            input.buildLog = ['Warning: Variables specified on the SimulationInput object with global scope' newline ...
                'will not be resolved by ''existsInGlobalScope''.' newline];
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "WARNING");
            testCase.verifyTrue(any(contains(out.warnings, 'SimulationInput object with global scope')));
            testCase.verifyEqual(out.buildLog, input.buildLog);
        end
        function wrappedRuntimeWarningRemainsVisible(testCase)
            input = emptyOutput();
            input.buildLog = ['[' char(8) 'Warning: Unmapped model port.' newline 'Call stack retained.]' char(8)];
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.warnings, "SIL runtime: Unmapped model port.");
            testCase.verifyEqual(out.buildLog, input.buildLog);
        end
        function completeAllowlistedPluginNoiseDoesNotWarn(testCase)
            input = emptyOutput();
            input.buildLog = char(pluginWarning());
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "PASSED");
            testCase.verifyEmpty(out.warnings);
        end
        function incompletePluginWarningRemainsVisible(testCase)
            input = emptyOutput();
            input.buildLog = 'Warning: Failed to register requirement link type "codebeamer_rmi".';
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "WARNING");
            testCase.verifyNumElements(out.warnings, 1);
        end
        function errorsDominateRuntimeWarnings(testCase)
            input = emptyOutput();
            input.errors = "Compilation failed";
            input.buildLog = char(pluginWarning() + "Warning: Missing model interface." + newline);
            out = finalize_sil_diagnostics(input);
            testCase.verifyEqual(out.status, "FAILED");
            testCase.verifyEqual(out.errors, "Compilation failed");
            testCase.verifyEqual(out.warnings, "SIL runtime: Missing model interface.");
        end
    end
end

function out = emptyOutput()
out = struct('config', struct(), 'buildLog', '', 'errors', strings(0), 'warnings', strings(0));
end

function text = pluginWarning()
text = "Warning: Failed to register requirement link type ""codebeamer_rmi""." + newline ...
    + "Error message: Unable to resolve the name 'linktypes.codebeamer_rmi'." + newline;
end
