% RASP Stage 12: run the existing requirements-based suite against compiled SIL code.
% Run: matlab -batch "run('pipeline/stage12_software_in_the_loop_testing/run_sil_testing.m')"
% RASP_RUN_ID optionally overrides the run identifier. This release gate always runs ALL tests.
runStage12(fileparts(fileparts(fileparts(mfilename('fullpath')))));

function runStage12(repoRoot)
originalPath = path;
pathCleanup = onCleanup(@() path(originalPath));
addpath(fullfile(repoRoot, 'pipeline', 'stage12_software_in_the_loop_testing'), ...
    fullfile(repoRoot, 'pipeline', 'stage10_model_in_the_loop_testing'), ...
    fullfile(repoRoot, 'pipeline', 'stage6_autosar_configuration'));
runId = string(getenv('RASP_RUN_ID'));
if runId == "", runId = "RUN-" + string(year(datetime('now'))) + "-0001"; end
if isempty(regexp(char(runId), '^[A-Za-z0-9_-]+$', 'once'))
    error('RASP:InvalidRunId', 'RASP_RUN_ID may contain only letters, numbers, underscores and hyphens.');
end
artifactDir = fullfile(repoRoot, 'artifacts', 'stage12');
if ~isfolder(artifactDir), mkdir(artifactDir); end
logFile = fullfile(repoRoot, 'logs', "stage12_" + runId + "_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".log");
fid = fopen(logFile, 'w');
assert(fid >= 0, 'RASP:LogOpen', 'Cannot open Stage 12 log.');
logCleanup = onCleanup(@() fclose(fid));
logMsg = @(message) fprintf(fid, '%s %s\n', char(datetime('now')), message);
out = struct('runId', runId, 'generatedAt', string(datetime('now', 'Format', "yyyy-MM-dd'T'HH:mm:ss")), ...
    'status', "FAILED", 'modelFile', "", 'modelFileSha256', "", ...
    'testFile', "tests/test_manager/iacc_dtc_manager_tests.mldatx", 'resultsFile', "", ...
    'config', struct(), 'runSummary', struct('outcome', "NOT_RUN", 'duration', 0), ...
    'results', struct('outcome', {}), 'requirements', struct('status', {}), 'ref', [], ...
    'comparison', struct('milCycles', 0, 'silCycles', 0, 'cycles', table(), ...
        'signals', struct('status', {}), 'problems', strings(0)), ...
    'codeRows', struct('status', {}), 'tolerances', struct('defaultAbsolute', 0, 'signals', []), ...
    'buildLog', '', 'checks', struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {}), ...
    'findings', struct('check', {}, 'severity', {}, 'location', {}, 'message', {}), ...
    'errors', strings(0), 'warnings', strings(0), 'assumptions', strings(0), 'logFile', string(logFile));
try
    fprintf('STEP 1: validating Stage 10/11 gates and artifact hashes.\n');
    s10 = jsondecode(fileread(fullfile(repoRoot, 'artifacts', 'stage10', 'stage10_status.json')));
    s11 = jsondecode(fileread(fullfile(repoRoot, 'artifacts', 'stage11', 'stage11_status.json')));
    assert(any(string(s10.status) == ["PASSED", "WARNING"]) && any(string(s11.status) == ["PASSED", "WARNING"]), ...
        'RASP:Gate', 'Stage 10 and Stage 11 must have passed before SIL.');
    milResults = jsondecode(fileread(fullfile(repoRoot, 'artifacts', 'stage10', 'mil_test_results.json')));
    assert(string(milResults.metrics.scope) == "ALL" && milResults.metrics.failed == 0 && ...
        milResults.metrics.passed == milResults.metrics.testsTotal && ...
        milResults.metrics.requirementsVerified == milResults.metrics.requirements, ...
        'RASP:MilGate', 'Stage 10 must verify all tests and requirements with scope ALL.');
    m9 = jsondecode(fileread(fullfile(repoRoot, 'artifacts', 'stage9', 'test_suite_manifest.json')));
    dataset = jsondecode(fileread(fullfile(repoRoot, 'artifacts', 'stage8', 'normalized_test_dataset.json')));
    tests = dataset.tests;
    assert(numel(unique(string({tests.scenario}))) == 1 && numel(m9.inputFiles) == 1, ...
        'RASP:Scenario', 'Stage 12 currently supports exactly one scenario.');
    out.modelFile = string(s11.modelFile);
    modelFile = fullfile(repoRoot, out.modelFile);
    out.modelFileSha256 = string(file_sha256(modelFile));
    assert(out.modelFileSha256 == string(s11.modelFileSha256) && ...
        out.modelFileSha256 == string(milResults.modelFileSha256) && ...
        out.modelFileSha256 == string(m9.modelFileSha256), 'RASP:ModelHash', 'Approved model hashes differ.');
    packageDir = fullfile(repoRoot, s11.codePackage);
    manifest = jsondecode(fileread(fullfile(packageDir, 'code_generation_manifest.json')));
    for record = manifest(:)'
        assert(out.modelFileSha256 == string(record.model.sha256), 'RASP:CodeModelHash', 'Code manifest model hash differs.');
        for entry = record.files(:)'
            assert(string(file_sha256(fullfile(packageDir, entry.path))) == string(entry.sha256), ...
                'RASP:PackageHash', 'Stage 11 file changed: %s', entry.path);
        end
    end
    testFile = fullfile(repoRoot, out.testFile);
    harnessFile = fullfile(repoRoot, m9.harness.file);
    inputMat = fullfile(repoRoot, m9.inputFiles(1).file);
    milLog = fullfile(repoRoot, 'artifacts', 'stage10', 'simulation_log.csv');
    inputFiles = {modelFile, testFile, harnessFile, inputMat, milLog};
    keys = ["model", "test", "harness", "mat", "milLog"];
    hashes = struct();
    for k = 1:numel(keys)
        hashes.(keys(k) + "Before") = string(file_sha256(inputFiles{k}));
    end
    out.tolerances = jsondecode(fileread(fullfile(repoRoot, 'checks', 'sil', 'mil_sil_tolerances.json')));
    fprintf('STEP 2: isolating build files and configuring SIL in memory.\n');
    bdclose('all');
    sltest.testmanager.close;
    sltest.testmanager.clear;
    sltest.testmanager.clearResults;
    workDir = tempname;
    mkdir(workDir);
    originalDir = pwd;
    originalFileGen = Simulink.fileGenControl('getConfig');
    executionCleanup = onCleanup(@() cleanupExecution(originalDir, originalFileGen, workDir));
    Simulink.fileGenControl('set', 'CacheFolder', workDir, 'CodeGenFolder', workDir, 'createDir', true);
    cd(workDir);
    [modelFolder, modelName] = fileparts(modelFile);
    addpath(modelFolder, fullfile(repoRoot, 'requirements'), fileparts(harnessFile));
    load_system(modelName);
    savedHardware = string(get_param(modelName, 'ProdHWDeviceType'));
    out.config = read_host_validation_profile(fullfile(repoRoot, 'checks', 'sil', 'host_validation_profile.json'), ...
        string(computer('arch')), savedHardware);
    set_param(modelName, 'ProdHWDeviceType', char(out.config.silHardware));
    out.config.solverType = string(get_param(modelName, 'SolverType'));
    out.config.solver = string(get_param(modelName, 'Solver'));
    out.config.fixedStep = string(get_param(modelName, 'FixedStep'));
    out.config.release = string(version('-release'));
    out.config.harness = "DtcHarness";
    out.config.scope = "ALL";
    out.config.allCasesSil = true;
    out.config.caseModes = strings(0);
    out.config.silBuildFound = false;
    tf = sltest.testmanager.load(testFile);
    suites = tf.getTestSuites;
    configuredIds = strings(0);
    for s = 1:numel(suites)
        cases = suites(s).getTestCases;
        for c = 1:numel(cases)
            cases(c).setProperty('SimulationMode', 'Software-in-the-Loop (SIL)');
            cases(c).Enabled = true;
            mode = string(cases(c).getProperty('SimulationMode'));
            out.config.caseModes(end + 1) = mode;
            out.config.allCasesSil = out.config.allCasesSil && mode == "Software-in-the-Loop (SIL)";
            configuredIds(end + 1) = string(cases(c).Name);
        end
    end
    selectedIds = string({tests.testId});
    assert(isequal(sort(configuredIds(:)), sort(selectedIds(:))), ...
        'RASP:TestIds', 'Test Manager case IDs differ from the normalized dataset.');
    fprintf('STEP 3: running all %d Test Manager cases against compiled SIL code.\n', numel(selectedIds));
    tStart = tic;
    % Capture build output even when Test Manager throws, then report it in the persistent log.
    out.buildLog = filter_unrelated_plugin_warnings(evalc('try; rs = sltest.testmanager.run; catch runError; end'));
    fprintf('%s', out.buildLog);
    if exist('runError', 'var'), rethrow(runError); end
    out.runSummary = struct('outcome', string(rs.Outcome), 'duration', toc(tStart));
    sltest.testmanager.exportResults(rs, fullfile(repoRoot, 'tests', 'test_results', 'sil_results.mldatx'));
    out.resultsFile = "tests/test_results/sil_results.mldatx";
    byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
    fileResults = rs.getTestFileResults;
    for f = 1:numel(fileResults)
        suiteResults = fileResults(f).getTestSuiteResults;
        for s = 1:numel(suiteResults)
            caseResults = suiteResults(s).getTestCaseResults;
            for c = 1:numel(caseResults)
                cr = caseResults(c);
                reqIds = strings(0);
                for q = 1:numel(cr.Requirements)
                    reqIds(end + 1) = string(regexp(cr.Requirements(q).description, '^REQ-[A-Za-z0-9-]+', 'match', 'once'));
                end
                diag = [flattenMessages(cr.ErrorMessages, "error"), flattenMessages(cr.LogMessages, "log")];
                cause = string(cr.CauseOfFailure);
                if ~isempty(cause) && strlength(strjoin(cause, "")) > 0
                    diag(end + 1) = "cause: " + strjoin(cause, " ");
                end
                duration = cr.Duration;
                if isduration(duration), duration = seconds(duration); else, duration = double(duration); end
                byId(char(cr.Name)) = struct('outcome', string(cr.Outcome), 'suite', string(suiteResults(s).Name), ...
                    'duration', duration, 'requirements', reqIds, 'diagnostics', diag);
                fprintf('  %s: %s\n', cr.Name, cr.Outcome);
            end
        end
    end
    fprintf('STEP 4: running independent SIL timeline and comparing every cycle with MIL.\n');
    referenceLog = filter_unrelated_plugin_warnings(evalc('try; out.ref = run_reference_simulation(modelName, "DtcHarness", inputMat, tests, dataset.baseSampleTimeSeconds, "Software-in-the-loop (SIL)"); catch referenceError; end'));
    out.buildLog = [out.buildLog, referenceLog];
    fprintf('%s', referenceLog);
    if exist('referenceError', 'var'), rethrow(referenceError); end
    out.comparison = compare_mil_sil(milLog, out.ref.log, out.tolerances);
    buildDir = fullfile(workDir, modelName + "_autosar_rtw");
    out.config.silBuildFound = isfile(fullfile(buildDir, 'sil', 'sil_main.c')) && ...
        isfile(fullfile(workDir, modelName + "_sbs.mexa64"));
    fprintf('STEP 5: comparing SIL code with Stage 11 and checking unchanged inputs.\n');
    out.codeRows = compare_generated_code(buildDir, packageDir);
    close_system(modelName, 0);
    bdclose('all');
    sltest.testmanager.close;
    for k = 1:numel(keys)
        hashes.(keys(k) + "After") = string(file_sha256(inputFiles{k}));
    end
    [out.results, out.checks, out.findings, out.requirements] = evaluate_sil_results(struct( ...
        'tests', tests, 'byId', byId, 'selectedIds', selectedIds, 'ref', out.ref, 'scope', "ALL", ...
        'hashes', hashes, 'config', out.config, 'comparison', out.comparison, 'codeRows', out.codeRows));
    for f = out.findings(:)'
        logMsg(f.check + " " + f.severity + ": " + f.message);
        if f.severity == "error", out.errors(end + 1) = f.check + ": " + f.message;
        else, out.warnings(end + 1) = f.check + ": " + f.message; end
    end
    clear executionCleanup;
catch err
    out.errors(end + 1) = string(err.identifier) + ": " + string(err.message);
    logMsg(string(getReport(err, 'extended', 'hyperlinks', 'off')));
    fprintf('%s\n', getReport(err, 'extended', 'hyperlinks', 'off'));
end
out = finalize_sil_diagnostics(out);
out.metrics = struct('scope', 'ALL', 'testsTotal', numel(out.results), 'testsSelected', numel(out.results), ...
    'passed', sum(string([out.results.outcome]) == "Passed"), 'failed', sum(string([out.results.outcome]) == "Failed"), ...
    'notSelected', 0, 'requirements', numel(out.requirements), ...
    'requirementsVerified', sum(string([out.requirements.status]) == "Verified"), ...
    'signalsCompared', numel(out.comparison.signals), 'cyclesCompared', out.comparison.milCycles, ...
    'signalsDifferent', sum(string([out.comparison.signals.status]) ~= "EQUIVALENT"), ...
    'checks', numel(out.checks), 'errors', numel(out.errors), 'warnings', numel(out.warnings));
fprintf('STEP 6: persisting SIL evidence and reports.\n');
write_stage12_outputs(repoRoot, out);
logMsg("Stage 12: " + out.status);
fprintf('Stage 12 %s: %d/%d passed, %d cycles, %d errors.\n', out.status, out.metrics.passed, ...
    out.metrics.testsTotal, out.metrics.cyclesCompared, out.metrics.errors);
if out.status == "FAILED"
    error('RASP:Stage12Failed', '%s', strjoin(out.errors, newline));
end
end

function cleanupExecution(originalDir, originalFileGen, workDir)
bdclose('all');
sltest.testmanager.close;
cd(originalDir);
Simulink.fileGenControl('setConfig', 'config', originalFileGen);
if isfolder(workDir), rmdir(workDir, 's'); end
end

function out = flattenMessages(msgs, label)
out = strings(0);
if isempty(msgs), return; end
if isstruct(msgs)
    if isfield(msgs, 'TestCase')
        out = [out, label + ": " + reshape(string(msgs.TestCase), 1, [])];
    end
    if isfield(msgs, 'Simulation') && ~isempty(msgs.Simulation)
        for k = 1:numel(msgs.Simulation)
            out(end + 1) = label + ": " + string(jsonencode(msgs.Simulation(k)));
        end
    end
else
    out = label + ": " + reshape(string(msgs), 1, []);
end
out = out(strlength(out) > strlength(label) + 2);
end
