function result = validate_test_workbook(wb, ctx)
%VALIDATE_TEST_WORKBOOK Validate the Excel test input and build the normalized dataset.
%   ctx fields: modelPorts (struct array: name, direction, port, dataType),
%   spec (autosar_spec), requirements (active struct array), allRequirements,
%   baseSampleTime, testIdPattern, maxCycles, testTypes, workbookSha256.
%   result fields: checks, findings, dataset, mapping, scenarios, metrics.

rec = check_recorder();
fixedLabels = ["Test Line", "Trace", "Repeat", "Notes"];
rowLabels = ["Type", "Source", "PortIndex", "Interpolation", "Unit", "Reserved"];
firstDataRow = 9;
dataset = struct('testId', {}, 'requirementId', {}, 'scenario', {}, 'testLine', {}, 'testType', {}, ...
    'description', {}, 'repeatCycles', {}, 'durationSeconds', {}, 'startTimeSeconds', {}, ...
    'inputs', {}, 'expectedOutputs', {}, 'tolerance', {});
scenarios = struct('name', {}, 'inputs', {}, 'outputs', {}, 'lines', {}, 'cycles', {}, 'durationSeconds', {});

activeIds = string({ctx.requirements.RequirementID});
knownIds = string({ctx.allRequirements.RequirementID});
inactiveIds = setdiff(knownIds, activeIds);
seenTraces = strings(0);
modelIn = ctx.modelPorts(string({ctx.modelPorts.direction}) == "Inport");
modelOut = ctx.modelPorts(string({ctx.modelPorts.direction}) == "Outport");

rec.check("schema.sheet_names", "Sheet names match Scenario_<n>", ...
    ~isempty(wb.sheets));
if isempty(wb.sheets)
    rec.fail("schema.sheet_names", "workbook", "The workbook has no sheets.");
end
for s = wb.sheets
    name = s.name;
    ok = ~isempty(regexp(name, '^Scenario_\d+$', 'once'));
    if ~ok
        rec.fail("schema.sheet_names", name, "Sheet name does not match Scenario_<n>.");
        continue
    end
    grid = s.grid;
    [nRows, nCols] = size(grid);
    loc = @(r, c) sprintf("%s!%s%d", name, colName(c), r);

    % --- Header block ---
    if nRows < firstDataRow || nCols < 6
        rec.fail("schema.header_rows", name, sprintf("Sheet is %dx%d; at least 8 header rows and 6 columns are required.", nRows, nCols));
        continue
    end
    headerOk = true;
    for c = 1:4
        if ~sameText(grid{1, c}, fixedLabels(c)) || ~sameText(grid{2, c}, fixedLabels(c))
            headerOk = false;
            rec.fail("schema.header_rows", loc(2, c), "Expected the fixed column header '" + fixedLabels(c) + "' in rows 1 and 2.");
        end
    end
    for r = 1:numel(rowLabels)
        if ~sameText(grid{r + 2, 1}, rowLabels(r))
            headerOk = false;
            rec.fail("schema.header_rows", loc(r + 2, 1), "Expected the row label '" + rowLabels(r) + "'.");
        end
    end
    rec.check("schema.header_rows", "Header block follows the Simulink Test Excel layout", headerOk);

    % --- Signal columns ---
    signalCols = 5:nCols;
    names = strings(1, numel(signalCols));
    for k = 1:numel(signalCols)
        names(k) = textOf(grid{2, signalCols(k)});
    end
    groups = strings(1, numel(signalCols));
    carry = "";
    for k = 1:numel(signalCols)
        g = textOf(grid{1, signalCols(k)});
        if g ~= "", carry = g; end
        groups(k) = carry;
    end
    sources = strings(1, numel(signalCols));
    for k = 1:numel(signalCols)
        sources(k) = textOf(grid{4, signalCols(k)});
    end
    unlabeled = signalCols(names == "");
    rec.check("schema.no_unlabelled_columns", "No unlabelled signal columns", isempty(unlabeled));
    for c = unlabeled
        rec.fail("schema.no_unlabelled_columns", loc(2, c), "Signal column has no name.");
    end
    srcOk = true;
    for k = 1:numel(signalCols)
        expected = "Input";
        if groups(k) == "Expected Outputs", expected = "Expected Output"; end
        if ~any(groups(k) == ["Inputs", "Expected Outputs"]) || sources(k) ~= expected
            srcOk = false;
            rec.fail("schema.source_row", loc(4, signalCols(k)), ...
                "Source '" + sources(k) + "' does not match the group header '" + groups(k) + "'.");
        end
    end
    rec.check("schema.source_row", "Source row matches the Inputs / Expected Outputs group header", srcOk);
    isIn = groups == "Inputs" & sources == "Input";
    isOut = groups == "Expected Outputs" & sources == "Expected Output";
    rec.check("signals.has_inputs_and_outputs", "Sheet has input and expected-output columns", any(isIn) && any(isOut));
    if ~(any(isIn) && any(isOut))
        rec.fail("signals.has_inputs_and_outputs", name, "At least one input and one expected-output column are required.");
    end
    dupNames = unique(names(arrayfun(@(n) sum(names == n) > 1, names) & names ~= ""));
    rec.check("signals.unique_names", "Signal names are unique per sheet", isempty(dupNames));
    for d = dupNames, rec.fail("signals.unique_names", name, "Duplicate signal column '" + d + "'."); end

    % --- PortIndex, interpolation, type, model signal existence ---
    portIdx = nan(1, numel(signalCols));
    for k = 1:numel(signalCols)
        c = signalCols(k);
        p = grid{5, c};
        if isnumeric(p) && isscalar(p), pv = p; else, pv = str2double(textOf(p)); end
        if isnan(pv) || pv ~= fix(pv) || pv < 1
            rec.fail("schema.port_index", loc(5, c), "PortIndex must be a positive integer.");
        else
            portIdx(k) = pv;
        end
    end
    portOk = true;
    for sel = {isIn, isOut}
        p = sort(portIdx(sel{1}));
        if ~isempty(p) && (any(isnan(p)) || ~isequal(p, 1:numel(p)))
            portOk = false;
            rec.fail("schema.port_index", name, sprintf("PortIndex values [%s] are not unique and contiguous from 1.", num2str(p)));
        end
    end
    rec.check("schema.port_index", "PortIndex is a unique, contiguous integer per group", portOk && ~any(isnan(portIdx)));

    interpOk = true;
    for k = 1:numel(signalCols)
        c = signalCols(k);
        if ~sameText(grid{6, c}, "zoh")
            interpOk = false;
            rec.fail("schema.interpolation", loc(6, c), "Interpolation must be 'zoh' for integer and boolean signals.");
        end
    end
    rec.check("schema.interpolation", "Interpolation is zoh for all signals", interpOk);

    dtype = strings(1, numel(signalCols));
    existOk = true; portMatchOk = true; specOk = true;
    for k = 1:numel(signalCols)
        c = signalCols(k);
        if isIn(k), pool = modelIn; elseif isOut(k), pool = modelOut; else, continue; end
        hit = pool(string({pool.name}) == names(k));
        if isempty(hit)
            existOk = false;
            rec.fail("signals.exist_in_model", loc(2, c), "'" + names(k) + "' is not a root " + lower(pool(1).direction) + " of the model.");
            continue
        end
        dtype(k) = string(hit.dataType);
        if hit.port ~= portIdx(k)
            portMatchOk = false;
            rec.fail("signals.port_index_matches_model", loc(5, c), sprintf("PortIndex %g differs from model port %d for '%s'.", portIdx(k), hit.port, names(k)));
        end
        specPool = ctx.spec.inports;
        if ~isIn(k), specPool = ctx.spec.outports; end
        specNames = string({specPool.signal});
        if ~any(specNames == names(k))
            specOk = false;
            rec.fail("signals.match_autosar_spec", loc(2, c), "'" + names(k) + "' is not in autosar_spec.json.");
        end
    end
    rec.check("signals.exist_in_model", "Every signal column exists as a root port of the model", existOk);
    rec.check("signals.port_index_matches_model", "PortIndex equals the model port number", portMatchOk);
    rec.check("signals.match_autosar_spec", "Signal names match autosar_spec.json", specOk);
    missingIn = setdiff(string({modelIn.name}), names(isIn));
    rec.check("signals.all_inputs_covered", "Every model input has a test column", isempty(missingIn));
    for m = missingIn, rec.fail("signals.all_inputs_covered", name, "Model input '" + m + "' has no column."); end

    % --- Records ---
    dataRows = firstDataRow:nRows;
    blank = arrayfun(@(r) all(cellfun(@isBlank, grid(r, :))), dataRows);
    firstBlank = find(blank, 1);
    gapOk = isempty(firstBlank) || ~any(~blank(firstBlank:end));
    rec.check("records.no_blank_rows", "No blank rows inside the data block", gapOk);
    if ~gapOk
        rec.fail("records.no_blank_rows", name, sprintf("Blank row at %d followed by data.", dataRows(firstBlank)));
    end
    dataRows = dataRows(~blank);
    rec.check("records.not_empty", "Sheet has at least one test line", ~isempty(dataRows));
    if isempty(dataRows)
        rec.fail("records.not_empty", name, "No test lines found.");
        continue
    end

    lines = nan(1, numel(dataRows));
    clock = 0;
    totalCycles = 0;
    for i = 1:numel(dataRows)
        r = dataRows(i);
        % Test Line
        v = grid{r, 1};
        if isnumeric(v) && isscalar(v) && isfinite(v) && v == fix(v) && v >= 1
            lines(i) = v;
        else
            rec.fail("records.test_line", loc(r, 1), "Test Line must be a positive integer.");
        end
        % Trace -> test id and requirement id
        trace = textOf(grid{r, 2});
        tok = regexp(trace, ctx.testIdPattern, 'tokens', 'once');
        reqId = "";
        if isempty(tok)
            rec.fail("records.trace_format", loc(r, 2), "Trace '" + trace + "' does not match TC-<REQ-ID>-<NN>.");
        else
            reqId = string(tok{1});
        end
        if trace ~= "" && any(seenTraces == trace)
            rec.fail("records.unique_test_ids", loc(r, 2), "Duplicate test ID '" + trace + "'.");
        end
        seenTraces(end + 1) = trace; %#ok<AGROW>
        if reqId ~= ""
            if any(activeIds == reqId)
                rec.pass("records.requirement_exists");
            elseif any(inactiveIds == reqId)
                rec.fail("records.requirement_exists", loc(r, 2), "Requirement " + reqId + " is not Active.");
            else
                rec.fail("records.requirement_exists", loc(r, 2), "Requirement " + reqId + " does not exist in requirements.json.");
            end
        end
        % Repeat
        rep = grid{r, 3};
        repOk = isnumeric(rep) && isscalar(rep) && isfinite(rep) && rep == fix(rep) && rep >= 1;
        if ~repOk
            rec.fail("records.repeat", loc(r, 3), "Repeat must be a positive integer number of cycles.");
            rep = 0;
        end
        % Notes -> test type and description
        notes = textOf(grid{r, 4});
        testType = "functional";
        desc = notes;
        if notes == ""
            rec.fail("records.notes", loc(r, 4), "Notes is empty; it must describe the test as '<Type>: <description>'.");
        else
            sep = strfind(notes, ":");
            prefix = "";
            if ~isempty(sep), prefix = lower(strtrim(extractBefore(notes, sep(1)))); end
            if any(prefix == ctx.testTypes)
                testType = prefix;
                desc = strtrim(extractAfter(notes, sep(1)));
                rec.pass("records.notes");
            else
                rec.warn("records.test_type", loc(r, 4), "Notes has no recognised type prefix; the test type defaults to 'functional'.");
            end
        end
        % Values
        vals = struct('inputs', struct(), 'outputs', struct());
        for k = 1:numel(signalCols)
            c = signalCols(k);
            v = grid{r, c};
            [ok, msg] = checkValue(v, dtype(k));
            if ~ok
                rec.fail("records.values", loc(r, c), names(k) + ": " + msg);
                continue
            end
            rec.pass("records.values");
            if isIn(k), vals.inputs.(names(k)) = v; elseif isOut(k), vals.outputs.(names(k)) = v; end
        end
        duration = round(rep * ctx.baseSampleTime * 1e6) / 1e6;
        rec.pass("records.timing");
        dataset(end + 1) = struct('testId', trace, 'requirementId', reqId, 'scenario', name, 'testLine', lines(i), ...
            'testType', testType, 'description', desc, 'repeatCycles', rep, 'durationSeconds', duration, ...
            'startTimeSeconds', clock, 'inputs', vals.inputs, 'expectedOutputs', vals.outputs, 'tolerance', 0); %#ok<AGROW>
        clock = round((clock + duration) * 1e6) / 1e6;
        totalCycles = totalCycles + rep;
    end
    v = lines(~isnan(lines));
    rec.check("records.test_line", "Test Line is a unique, contiguous integer", numel(v) == numel(lines) && isequal(v, 1:numel(v)));
    if numel(v) == numel(lines) && ~isequal(v, 1:numel(v))
        rec.fail("records.test_line", name, "Test Line numbers are not unique and contiguous from 1.");
    end
    rec.check("records.trace_format", "Trace matches TC-<REQ-ID>-<NN>", true);
    rec.check("records.unique_test_ids", "Test IDs are unique", true);
    rec.check("records.requirement_exists", "Referenced requirements exist and are Active", true);
    rec.check("records.repeat", "Repeat is a positive integer", true);
    rec.check("records.notes", "Notes carry a test description", true);
    rec.check("records.test_type", "Notes start with a recognised test type", true);
    rec.check("records.values", "Values are finite integers within the signal data type", true);
    rec.check("records.timing", "Timing is consistent with the base sample time", true);
    rec.check("records.total_cycles", "Total cycles are within the sanity limit", totalCycles <= ctx.maxCycles);
    if totalCycles > ctx.maxCycles
        rec.fail("records.total_cycles", name, sprintf("Scenario runs %d cycles; the limit is %d.", totalCycles, ctx.maxCycles));
    end
    scenarios(end + 1) = struct('name', name, 'inputs', names(isIn), 'outputs', names(isOut), ...
        'lines', numel(dataRows), 'cycles', totalCycles, 'durationSeconds', clock); %#ok<AGROW>
end

% --- Requirement coverage ---
testedReqs = unique(string({dataset.requirementId}));
untested = setdiff(activeIds, testedReqs);
rec.check("coverage.requirements_tested", "Every Active requirement has at least one test", isempty(untested));
for u = untested
    rec.warn("coverage.requirements_tested", "requirements.json", "Active requirement " + u + " has no test line.");
end

mapping = struct('requirementId', {}, 'testIds', {}, 'testCount', {}, 'testTypes', {});
for q = unique(string({dataset.requirementId}), "stable")
    sel = dataset(string({dataset.requirementId}) == q);
    mapping(end + 1) = struct('requirementId', q, 'testIds', {string({sel.testId})}, 'testCount', numel(sel), ...
        'testTypes', {unique(string({sel.testType}))}); %#ok<AGROW>
end
for u = untested(:)'
    mapping(end + 1) = struct('requirementId', u, 'testIds', {strings(0)}, 'testCount', 0, 'testTypes', {strings(0)}); %#ok<AGROW>
end

[checks, findings] = rec.summary();
errCount = sum(string({findings.severity}) == "error");
result = struct('checks', checks, 'findings', findings, 'dataset', dataset, 'mapping', mapping, 'scenarios', scenarios, ...
    'metrics', struct('sheets', numel(wb.sheets), 'testLines', numel(dataset), ...
    'totalCycles', sum([dataset.repeatCycles]), 'totalDurationSeconds', sum([dataset.durationSeconds]), ...
    'requirementsCovered', numel(testedReqs), 'checks', numel(checks), 'errors', errCount, ...
    'warnings', sum(string({findings.severity}) == "warning")));
end

function [ok, msg] = checkValue(v, dtype)
ok = false; msg = "";
if islogical(v), v = double(v); end
if ~(isnumeric(v) && isscalar(v))
    msg = "value is empty or not numeric";
elseif ~isfinite(v)
    msg = "value is not finite";
elseif v ~= fix(v)
    msg = "value is not an integer (" + string(v) + ")";
else
    switch dtype
        case "boolean", lo = 0; hi = 1;
        case "uint8", lo = 0; hi = 255;
        case "uint16", lo = 0; hi = 65535;
        case "uint32", lo = 0; hi = 4294967295;
        case "int8", lo = -128; hi = 127;
        case "int16", lo = -32768; hi = 32767;
        case "int32", lo = -2147483648; hi = 2147483647;
        otherwise, lo = -Inf; hi = Inf;
    end
    if v < lo || v > hi
        msg = sprintf("value %g is outside %s range [%g, %g]", v, dtype, lo, hi);
    else
        ok = true;
    end
end
end

function t = textOf(v)
if isstring(v) || ischar(v)
    t = strtrim(string(v));
elseif isnumeric(v) && isscalar(v) && ~isnan(v)
    t = string(v);
else
    t = "";
end
t = t(1);
end

function tf = sameText(v, expected)
tf = strcmp(textOf(v), expected);
end

function tf = isBlank(v)
tf = isempty(v) || (isnumeric(v) && isscalar(v) && isnan(v)) || ((ischar(v) || isstring(v)) && strlength(strtrim(string(v))) == 0);
end

function s = colName(c)
s = "";
while c > 0
    r = mod(c - 1, 26);
    s = char('A' + r) + s;
    c = floor((c - 1) / 26);
end
s = string(s);
end
