function info = build_input_dataset(tests, inputOrder, baseSampleTime, outFile)
%BUILD_INPUT_DATASET Write the scenario inputs as a Simulink.SimulationData.Dataset MAT file.
%   tests: struct array of the normalized dataset for ONE scenario, in timeline order.
%   inputOrder: input signal names in model port order (element k feeds port k).
%   One sample is written per base-rate cycle, so no interpolation is involved.
%   info.endCycle(i) is the 1-based last cycle of test i; info.stopTime(i) its sample time.

cycles = [tests.repeatCycles];
endCycle = cumsum(cycles);
n = endCycle(end);
time = round((0:n - 1)' * baseSampleTime * 1e6) / 1e6;
data = zeros(n, numel(inputOrder), "uint8");
k = 0;
for i = 1:numel(tests)
    for r = 1:cycles(i)
        k = k + 1;
        for j = 1:numel(inputOrder)
            data(k, j) = uint8(tests(i).inputs.(char(inputOrder(j))));
        end
    end
end
ds = Simulink.SimulationData.Dataset;
for j = 1:numel(inputOrder)
    ts = timeseries(data(:, j), time, "Name", char(inputOrder(j)));
    ds = ds.addElement(ts, char(inputOrder(j)));
end
save(outFile, "ds");
info = struct('file', string(outFile), 'cycles', n, 'endCycle', endCycle, 'stopTime', time(endCycle)');
end
