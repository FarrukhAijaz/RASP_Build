classdef filter_unrelated_plugin_warningsTest < matlab.unittest.TestCase
    %FILTER_UNRELATED_PLUGIN_WARNINGSTEST Narrow unused plugin diagnostic policy.

    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage6_autosar_configuration')));
        end
    end

    methods (Test)
        function removesKnownBlocks(testCase)
            text = pluginWarning('intland_codebeamer_rmi') + pluginWarning('codebeamer_rmi');
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), "");
        end

        function preservesModelWarningsAndFailures(testCase)
            model = "Warning: Model codebeamer_input has an unmapped port." + newline ...
                + "Error: Required link codebeamer_rmi is broken." + newline;
            text = pluginWarning('codebeamer_rmi') + model;
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), model);
        end

        function preservesMismatchedDiagnostic(testCase)
            text = replace(pluginWarning('intland_codebeamer_rmi'), ...
                'linktypes.intland_codebeamer_rmi', 'linktypes.codebeamer_rmi');
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), text);
        end

        function preservesUnknownPlugin(testCase)
            text = pluginWarning('model_links');
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), text);
        end

        function preservesStandaloneWarning(testCase)
            text = 'Warning: Failed to register requirement link type "codebeamer_rmi".';
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), text);
        end

        function supportsMatlabConsoleWrappers(testCase)
            text = "[" + char(8) + strip(pluginWarning('codebeamer_rmi')) + "]" + char(8) + " " + newline;
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), "");
        end

        function supportsCRLFAndCharacterInput(testCase)
            text = char(replace(pluginWarning('codebeamer_rmi'), newline, char([13 10])));
            testCase.verifyEqual(filter_unrelated_plugin_warnings(text), '');
        end
    end
end

function text = pluginWarning(type)
text = "Warning: Failed to register requirement link type """ + string(type) + """." + newline ...
    + "Error message: Unable to resolve the name 'linktypes." + string(type) + "'." + newline;
end
