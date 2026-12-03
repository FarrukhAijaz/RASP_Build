function cmp = compare_mil_sil(milCsv, silLog, tolerances)
%COMPARE_MIL_SIL Compare the Stage 10 MIL simulation log with the SIL simulation log, cycle by cycle.
%   milCsv: path of artifacts/stage10/simulation_log.csv. silLog: table from run_reference_simulation.
%   tolerances: struct(defaultAbsolute, signals) from checks/sil/mil_sil_tolerances.json.
%   cmp.signals has one row per logged signal (cycles, max absolute difference, tolerance, status);
%   cmp.cycles holds the per-cycle MIL and SIL values; cmp.problems lists structural mismatches.

mil = readtable(milCsv);
cmp = struct('signals', struct('name', {}, 'kind', {}, 'cycles', {}, 'maxAbsDiff', {}, 'tolerance', {}, ...
    'differingCycles', {}, 'status', {}), 'cycles', table(), 'problems', strings(0), 'milCycles', height(mil), ...
    'silCycles', height(silLog));
if height(mil) ~= height(silLog)
    cmp.problems(end + 1) = sprintf("MIL log has %d cycles, SIL log has %d.", height(mil), height(silLog));
    return;
end
milNames = string(mil.Properties.VariableNames);
silNames = string(silLog.Properties.VariableNames);
if ~isequal(milNames, silNames)
    cmp.problems(end + 1) = "Signal columns differ: MIL [" + strjoin(milNames, ",") + "], SIL [" + strjoin(silNames, ",") + "].";
    return;
end

assert(isnumeric(tolerances.defaultAbsolute) && isscalar(tolerances.defaultAbsolute) && ...
    isfinite(tolerances.defaultAbsolute) && tolerances.defaultAbsolute >= 0, ...
    'RASP:InvalidTolerance', 'Default absolute tolerance must be finite and nonnegative.');
overrides = struct('name', {}, 'absolute', {});
if ~isempty(tolerances.signals)
    for s = tolerances.signals(:)'
        if ~isfield(s, "reason") || strlength(string(s.reason)) == 0 || ~isfield(s, "approvedBy") || strlength(string(s.approvedBy)) == 0
            cmp.problems(end + 1) = "Tolerance override for '" + string(s.name) + "' has no reason or approver; it is ignored.";
            continue;
        end
        assert(isnumeric(s.absolute) && isscalar(s.absolute) && isfinite(s.absolute) && s.absolute >= 0, ...
            'RASP:InvalidTolerance', 'Signal tolerance must be finite and nonnegative.');
        assert(any(milNames(3:end) == string(s.name)) && ~any(string({overrides.name}) == string(s.name)), ...
            'RASP:InvalidTolerance', 'Signal tolerance must reference a known signal exactly once.');
        overrides(end + 1) = struct('name', string(s.name), 'absolute', double(s.absolute)); %#ok<AGROW>
    end
end

outputName = milNames(end);
cycleTable = table(mil.time, mil.testLine, 'VariableNames', {'time', 'testLine'});
for name = milNames
    m = double(mil.(char(name)));
    s = double(silLog.(char(name)));
    d = abs(m - s);
    if name == "time"
        kind = "time";
        tol = 1e-9;
    elseif name == "testLine"
        kind = "testLine";
        tol = 0;
    else
        kind = "signal";
        tol = double(tolerances.defaultAbsolute);
        hit = overrides(string([overrides.name]) == name);
        if ~isempty(hit), tol = hit(1).absolute; end
    end
    bad = d > tol | isnan(d);
    cmp.signals(end + 1) = struct('name', name, 'kind', kind, 'cycles', numel(d), 'maxAbsDiff', max(d), ...
        'tolerance', tol, 'differingCycles', sum(bad), 'status', ternary(any(bad), "DIFFERENT", "EQUIVALENT")); %#ok<AGROW>
    if kind == "signal"
        cycleTable.(char(name + "_mil")) = m;
        cycleTable.(char(name + "_sil")) = s;
    end
end
cycleTable.(char(outputName + "_diff")) = abs(double(mil.(char(outputName))) - double(silLog.(char(outputName))));
cmp.cycles = cycleTable;
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
