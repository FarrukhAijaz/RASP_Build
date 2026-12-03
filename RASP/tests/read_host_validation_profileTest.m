classdef read_host_validation_profileTest < matlab.unittest.TestCase
    %READ_HOST_VALIDATION_PROFILETEST Explicit host scope without production-target acceptance.
    properties (TestParameter)
        invalidProfile = struct( ...
            'wrongSchema', struct('field', 'schemaVersion', 'value', '2.0.0'), ...
            'wrongMode', struct('field', 'validationMode', 'value', 'ECU'), ...
            'wrongArchitecture', struct('field', 'architecture', 'value', 'win64'), ...
            'wrongDevice', struct('field', 'hardwareDevice', 'value', 'ARM Compatible->ARM Cortex'), ...
            'persistentOverride', struct('field', 'inMemoryOnly', 'value', false), ...
            'numericBoolean', struct('field', 'inMemoryOnly', 'value', 1), ...
            'numericId', struct('field', 'id', 'value', 5), ...
            'unsafeId', struct('field', 'id', 'value', '../profile'), ...
            'emptyId', struct('field', 'id', 'value', ''));
    end
    methods (TestClassSetup)
        function addSource(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, 'pipeline', 'stage12_software_in_the_loop_testing')));
        end
    end
    methods (Test)
        function validDeclaredProfilePreservesSavedTarget(testCase)
            repo = fileparts(fileparts(mfilename('fullpath')));
            file = fullfile(repo, 'checks', 'sil', 'host_validation_profile.json');
            config = read_host_validation_profile(file, "glnxa64", "Intel->x86-64 (Windows64)");
            testCase.verifyTrue(config.hostProfileDeclared);
            testCase.verifyTrue(config.hardwareOverridden);
            testCase.verifyEqual(config.savedHardware, "Intel->x86-64 (Windows64)");
            testCase.verifyEqual(config.silHardware, "Intel->x86-64 (Linux 64)");
            testCase.verifyEqual(config.hostProfileId, "linux_x86_64_host_sil");
            testCase.verifyEqual(config.validationMode, "HOST_SIL");
        end
        function missingProfileRetainsUnconfirmedLegacyBehavior(testCase)
            config = read_host_validation_profile(tempname, "glnxa64", "Intel->x86-64 (Windows64)");
            testCase.verifyFalse(config.hostProfileDeclared);
            testCase.verifyTrue(config.hardwareOverridden);
            testCase.verifyEmpty(config.hostProfileId{1});
        end
        function matchingSavedTargetNeedsNoOverride(testCase)
            config = read_host_validation_profile(tempname, "glnxa64", "Intel->x86-64 (Linux 64)");
            testCase.verifyFalse(config.hardwareOverridden);
            testCase.verifyFalse(config.hostProfileDeclared);
        end
        function unsupportedHostFails(testCase)
            testCase.verifyError(@() read_host_validation_profile(tempname, "win64", "saved"), 'RASP:Host');
        end
        function unsupportedProfileFails(testCase, invalidProfile)
            profile = validProfile();
            profile.(invalidProfile.field) = invalidProfile.value;
            file = writeProfile(testCase, jsonencode(profile));
            testCase.verifyError(@() read_host_validation_profile(file, "glnxa64", "saved"), 'RASP:HostProfile');
        end
        function incompleteProfileFails(testCase)
            file = writeProfile(testCase, '{"schemaVersion":"1.0.0"}');
            testCase.verifyError(@() read_host_validation_profile(file, "glnxa64", "saved"), 'RASP:HostProfile');
        end
        function nonObjectProfileFails(testCase)
            file = writeProfile(testCase, '[]');
            testCase.verifyError(@() read_host_validation_profile(file, "glnxa64", "saved"), 'RASP:HostProfile');
        end
        function malformedJsonFails(testCase)
            file = writeProfile(testCase, '{');
            testCase.verifyError(@() read_host_validation_profile(file, "glnxa64", "saved"), 'MATLAB:json:ExpectedNameOrEndAtEnd');
        end
    end
end

function profile = validProfile()
repo = fileparts(fileparts(mfilename('fullpath')));
profile = jsondecode(fileread(fullfile(repo, 'checks', 'sil', 'host_validation_profile.json')));
end

function file = writeProfile(testCase, text)
fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
file = fullfile(fixture.Folder, 'profile.json');
fid = fopen(file, 'w');
assert(fid >= 0, 'RASP:TestFixture', 'Cannot open profile fixture.');
cleanup = onCleanup(@() fclose(fid));
fwrite(fid, text);
end
