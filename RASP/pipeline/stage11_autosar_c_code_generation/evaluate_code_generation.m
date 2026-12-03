function [checks, findings] = evaluate_code_generation(in)
%EVALUATE_CODE_GENERATION Verify the generated AUTOSAR code against the spec, the Stage 6 ARXML and the code policies.
%   in fields: gen, analysis, spec, genDir, arxmlSummary, referenceSummary, requirementIds, modelHashBefore,
%   modelHashAfter, approvalCount.
%   Returns the check list (id, title, outcome, errors, warnings) and the findings (check, severity, location, message).

checks = struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {});
findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
gen = in.gen;
spec = in.spec;
modelName = gen.modelName;

% C11-01 Configuration used for code generation
begin = numel(findings);
s = gen.settings;
if isempty(fieldnames(s))
    add("C11-01", "error", "model", "Model settings could not be read; the model did not load.");
else
    expectEqual("C11-01", "SystemTargetFile", s.SystemTargetFile, "autosar.tlc");
    expectEqual("C11-01", "AutosarSchemaVersion", s.AutosarSchemaVersion, string(spec.schemaVersion));
    expectEqual("C11-01", "TargetLang", s.TargetLang, "C");
    expectEqual("C11-01", "SolverType", s.SolverType, "Fixed-step");
    if abs(str2double(s.FixedStep) - spec.baseStepSeconds) > eps
        add("C11-01", "error", "FixedStep", "Fixed step " + s.FixedStep + " differs from the spec base step " + spec.baseStepSeconds + ".");
    end
    if s.SupportNonFinite ~= "off"
        add("C11-01", "warning", "SupportNonFinite", "Non-finite support is " + s.SupportNonFinite + "; expected off for integer-only code.");
    end
end
validateOutput = filter_unrelated_plugin_warnings(gen.validateOutput);
if contains(lower(validateOutput), "error")
    add("C11-01", "error", "autosar.api.validateModel", firstMatchingLine(validateOutput, "error"));
end
finish("C11-01", "Model configuration is valid for AUTOSAR code generation", begin);

% C11-02 Code generation result and expected files
begin = numel(findings);
if strlength(gen.buildError) > 0
    add("C11-02", "error", "slbuild", "Code generation failed: " + gen.buildError);
end
sourceFile = fullfile(in.genDir, "source", modelName + ".c");
expectedFiles = fullfile(in.genDir, ["source/" + modelName + ".c", "include/" + modelName + ".h", ...
    "include/" + modelName + "_types.h", "include/" + modelName + "_private.h"]);
expectedFiles = [expectedFiles, fullfile(in.genDir, "arxml", modelName + ["_component", "_datatype", "_interface", "_implementation"] + ".arxml")];
for f = expectedFiles
    if ~isfile(f)
        add("C11-02", "error", relativeTo(in.genDir, f), "Expected generated file is missing.");
    elseif dir(f).bytes == 0
        add("C11-02", "error", relativeTo(in.genDir, f), "Generated file is empty.");
    end
end
if isempty(dir(fullfile(in.genDir, "coder_report", "*.html")))
    add("C11-02", "error", "coder_report", "The code generation report was not produced.");
end
for line = splitlines(filter_unrelated_plugin_warnings(gen.buildOutput))'
    if contains(line, "Warning:", "IgnoreCase", true)
        add("C11-02", "warning", "slbuild", strtrim(line));
    end
end
finish("C11-02", "AUTOSAR C code and ARXML generated without errors", begin);

% C11-03 Entry points and interface access in the C source
begin = numel(findings);
code = "";
if isfile(sourceFile)
    code = string(fileread(sourceFile));
    for fn = string(struct2cell(spec.runnables))'
        if isempty(regexp(code, "(?m)^\s*void\s+" + fn + "\s*\(", "once"))
            add("C11-03", "error", modelName + ".c", "Runnable function " + fn + " is not defined in the generated source.");
        end
    end
    for port = [string({spec.inports.port}), string({spec.outports.port})]
        if ~contains(code, port)
            add("C11-03", "error", modelName + ".c", "Port " + port + " is not accessed in the generated source.");
        end
    end
    for prm = string({spec.calibrationParameters.name})
        if ~contains(code, prm)
            add("C11-03", "error", modelName + ".c", "Calibration parameter " + prm + " is not used in the generated source.");
        end
    end
end
finish("C11-03", "Runnables, ports and calibration parameters are present in the generated code", begin);

% C11-04 ARXML well-formed and consistent with the AUTOSAR spec
begin = numel(findings);
a = in.arxmlSummary;
for b = a.badFiles(:)'
    add("C11-04", "error", "arxml/" + b, "ARXML file is missing, empty or not well-formed.");
end
if isempty(a.badFiles)
    expectSet("C11-04", "software component", a.components, string(spec.component.name));
    expectSet("C11-04", "runnables", a.runnables, string(struct2cell(spec.runnables))');
    expectSet("C11-04", "receiver ports", a.receiverPorts, string({spec.inports.port}));
    expectSet("C11-04", "sender ports", a.senderPorts, string({spec.outports.port}));
    for problem = validate_autosar_entrypoints(a, spec)'
        add("C11-04", "error", "arxml", problem);
    end
    if isempty(regexp(a.schemaLocation, 'AUTOSAR_\d+\.xsd', 'once'))
        add("C11-04", "error", "arxml", "No AUTOSAR XSD schema location found (got '" + a.schemaLocation + "').");
    end
end
finish("C11-04", "Generated ARXML is well-formed and matches the AUTOSAR specification", begin);

% C11-05 Generated ARXML structure equals the Stage 6 ARXML
begin = numel(findings);
r = in.referenceSummary;
if isempty(a.badFiles)
    if a.schemaLocation ~= r.schemaLocation
        add("C11-05", "error", "arxml", "Schema location '" + a.schemaLocation + "' differs from Stage 6 ('" + r.schemaLocation + "').");
    end
    expectSet("C11-05", "components vs Stage 6", a.components, r.components);
    expectSet("C11-05", "receiver ports vs Stage 6", a.receiverPorts, r.receiverPorts);
    expectSet("C11-05", "sender ports vs Stage 6", a.senderPorts, r.senderPorts);
    expectSet("C11-05", "runnables vs Stage 6", a.runnables, r.runnables);
    expectSet("C11-05", "interfaces vs Stage 6", string({a.interfaces.name}), string({r.interfaces.name}));
    expectSet("C11-05", "implementation types vs Stage 6", a.implementationTypes, r.implementationTypes);
    expectSet("C11-05", "parameters vs Stage 6", string({a.parameters.name}), string({r.parameters.name}));
    for field = ["runnableSymbols", "initEvents", "timingEvents"]
        actual = a.(field);
        reference = r.(field);
        [~, actualOrder] = sort(string({actual.name}));
        [~, referenceOrder] = sort(string({reference.name}));
        if ~isequal(actual(actualOrder), reference(referenceOrder))
            add("C11-05", "error", "arxml", field + " differ from the Stage 6 ARXML.");
        end
    end
end
finish("C11-05", "Generated ARXML has the same structure as the Stage 6 ARXML", begin);

% C11-06 Strict C compilation
begin = numel(findings);
if isempty(in.analysis.compile)
    add("C11-06", "error", "gcc", "No C file was compiled.");
end
for c = in.analysis.compile(:)'
    if c.exitCode ~= 0
        add("C11-06", "error", c.file, "gcc failed (" + c.role + "): " + firstMatchingLine(c.output, "error"));
    elseif c.warnings > 0
        sev = "warning";
        if c.role == "generated", sev = "error"; end
        add("C11-06", sev, c.file, c.warnings + " gcc warning(s) (" + c.role + "): " + firstMatchingLine(c.output, "warning:"));
    end
end
finish("C11-06", "Generated C code compiles with strict gcc warnings (C99)", begin);

% C11-07 Static analysis
begin = numel(findings);
t = in.analysis.tidy;
if ~t.available
    add("C11-07", "error", "clang-tidy", "No static analyzer is available; the generated code cannot be analysed.");
else
    for f = t.findings(:)'
        if f.approved
            add("C11-07", "warning", f.file + ":" + f.line, "Approved finding " + f.check + ": " + f.message);
        else
            add("C11-07", "error", f.file + ":" + f.line, f.check + ": " + f.message);
        end
    end
    if isempty(t.findings) && t.exitCode ~= 0
        add("C11-07", "error", "clang-tidy", "clang-tidy exited with code " + t.exitCode + ": " + firstMatchingLine(t.output, "error"));
    end
end
if ~in.analysis.polyspaceLicensed
    add("C11-07", "warning", "Polyspace", "Polyspace Bug Finder is not licensed; gcc strict warnings and clang-tidy (clang-analyzer, bugprone, cert) were used instead.");
end
finish("C11-07", "Static analysis of the generated code has no unapproved findings", begin);

% C11-08 Requirement traceability in the code
begin = numel(findings);
allText = code;
for h = dir(fullfile(in.genDir, "include", "*.h"))'
    allText = allText + string(fileread(fullfile(h.folder, h.name)));
end
if isempty(in.requirementIds)
    add("C11-08", "error", "requirements", "No verified requirement IDs were provided to trace into the code.");
end
for id = in.requirementIds(:)'
    if ~contains(allText, id)
        add("C11-08", "error", modelName + ".c", "Requirement " + id + " is not referenced in the generated code comments.");
    end
end
finish("C11-08", "Every verified requirement is referenced in the generated code", begin);

% C11-09 Integer-only code policy (no floating point)
begin = numel(findings);
stripped = regexprep(allText, '/\*[\s\S]*?\*/', '');
stripped = regexprep(stripped, '//[^\n]*', '');
hit = regexp(stripped, '\<(float|double|real_T|real32_T|real64_T|float32|float64)\>', 'match');
if ~isempty(hit)
    add("C11-09", "error", "source", "Floating-point types in generated code: " + strjoin(unique(string(hit)), ", ") + ".");
end
finish("C11-09", "Generated code contains no floating-point types", begin);

% C11-10 Approved model untouched
begin = numel(findings);
if in.modelHashBefore ~= in.modelHashAfter
    add("C11-10", "error", "model", "The approved model file changed during code generation.");
end
finish("C11-10", "Approved model file is unchanged by code generation", begin);

    function add(check, severity, location, message)
        findings(end + 1) = struct('check', string(check), 'severity', string(severity), ...
            'location', string(location), 'message', string(message));
    end
    function expectEqual(check, name, actual, expected)
        if string(actual) ~= string(expected)
            add(check, "error", name, name + " is '" + string(actual) + "'; expected '" + string(expected) + "'.");
        end
    end
    function expectSet(check, name, actual, expected)
        actual = sort(unique(string(actual(:))));
        expected = sort(unique(string(expected(:))));
        if ~isequal(actual, expected)
            missing = setdiff(expected, actual);
            extra = setdiff(actual, expected);
            add(check, "error", "arxml", name + ": missing [" + strjoin(missing, ", ") + "], unexpected [" + strjoin(extra, ", ") + "].");
        end
    end
    function finish(id, title, firstIndex)
        mine = findings(firstIndex + 1:end);
        nErr = sum(string([mine.severity]) == "error");
        nWarn = sum(string([mine.severity]) == "warning");
        outcome = "passed";
        if nErr > 0, outcome = "failed"; elseif nWarn > 0, outcome = "warning"; end
        checks(end + 1) = struct('id', string(id), 'title', string(title), 'outcome', outcome, 'errors', nErr, 'warnings', nWarn);
    end
end

function line = firstMatchingLine(text, pattern)
lines = splitlines(string(text));
hit = lines(contains(lines, pattern, "IgnoreCase", true));
if isempty(hit)
    line = "see log";
else
    line = strtrim(hit(1));
end
end

function rel = relativeTo(root, path)
rel = replace(string(path), string(root) + filesep, "");
end
