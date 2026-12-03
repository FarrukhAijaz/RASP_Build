function ref = run_reference_simulation(modelName, harnessName, inputMat, tests, baseSampleTime, simulationMode)
%RUN_REFERENCE_SIMULATION Simulate a scenario once on the harness and read the outputs at each line end.
%   tests: normalized dataset entries of ONE scenario in timeline order. The model and the folder holding
%   the external harness must be on the MATLAB path. The result is an independent actual-versus-expected
%   source: Test Manager replays the timeline once per case, this runs it once.
%   simulationMode (optional): run the top model in the requested mode, for example
%   'Software-in-the-loop (SIL)'. Empty preserves the original harness-based MIL path.
%   ref.rows(i) has testId, expected, actual (strings "name=value;..."), match, and sample time;
%   ref.log is a table with every base-rate cycle (time, inputs, outputs, test line).

if nargin < 6, simulationMode = ""; end
load_system(char(modelName));
simulationTarget = harnessName;
if strlength(string(simulationMode)) > 0
    simulationTarget = modelName;
else
    sltest.harness.load(char(modelName), char(harnessName));
    harnessCleanup = onCleanup(@() sltest.harness.close(char(modelName), char(harnessName)));
end

loaded = load(inputMat);
names = fieldnames(loaded);
ds = loaded.(names{1});
cycles = [tests.repeatCycles];
endCycle = cumsum(cycles);
stopTime = round((endCycle(end) - 1) * baseSampleTime * 1e6) / 1e6;

in = make_reference_simulation_input(simulationTarget, ds, stopTime, simulationMode);
out = sim(in);
yout = out.yout;
stopEvent = string(out.SimulationMetadata.ExecutionInfo.StopEvent);

outputNames = string(fieldnames(tests(1).expectedOutputs))';
inputNames = string(fieldnames(tests(1).inputs))';
series = struct();
for n = outputNames
    series.(n) = yout.getElement(char(n)).Values;
end
nCycles = endCycle(end);
time = series.(outputNames(1)).Time;
lineOfCycle = zeros(nCycles, 1);
first = 1;
for i = 1:numel(tests)
    lineOfCycle(first:endCycle(i)) = tests(i).testLine;
    first = endCycle(i) + 1;
end
logTable = table(time(:), lineOfCycle, 'VariableNames', {'time', 'testLine'});
for n = inputNames
    logTable.(char(n)) = double(ds.getElement(char(n)).Data(:));
end
for n = outputNames
    logTable.(char(n)) = double(series.(n).Data(:));
end

rows = struct('testId', {}, 'expected', {}, 'actual', {}, 'match', {}, 'sampleTime', {});
for i = 1:numel(tests)
    expText = strings(0);
    actText = strings(0);
    match = true;
    for n = outputNames
        e = double(tests(i).expectedOutputs.(char(n)));
        a = double(series.(n).Data(endCycle(i)));
        expText(end + 1) = n + "=" + e; %#ok<AGROW>
        actText(end + 1) = n + "=" + a; %#ok<AGROW>
        match = match && abs(a - e) <= double(tests(i).tolerance);
    end
    rows(end + 1) = struct('testId', string(tests(i).testId), 'expected', strjoin(expText, ";"), ...
        'actual', strjoin(actText, ";"), 'match', match, 'sampleTime', time(endCycle(i))); %#ok<AGROW>
end
ref = struct('rows', rows, 'log', logTable, 'stopTime', stopTime, 'stopEvent', stopEvent, ...
    'cycles', nCycles, 'loggedCycles', numel(time));
end
