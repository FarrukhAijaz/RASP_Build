function an = analyze_generated_code(genDir, approvals)
%ANALYZE_GENERATED_CODE Compile the generated C code with strict gcc warnings and run clang-tidy on it.
%   The BSW stub headers shipped with AUTOSAR Blockset are used only to compile; they are not part of the
%   deliverable. Polyspace is used when licensed, otherwise its absence is reported.
%   Returns: compile (per file), tidy (availability, findings, approvals), tools, polyspaceLicensed.

rteRoot = fullfile(matlabroot, "toolbox", "coder", "autosar", "rte");
includeDirs = [fullfile(genDir, "include"), fullfile(genDir, "rte_stub"), fullfile(rteRoot, "lst"), string(rteRoot)];
includeFlags = strjoin("-I" + quoted(includeDirs), " ");
sources = dir(fullfile(genDir, "source", "*.c"));
stubSources = dir(fullfile(genDir, "rte_stub", "*.c"));

an = struct('compile', struct('file', {}, 'role', {}, 'exitCode', {}, 'output', {}, 'warnings', {}), ...
    'tools', struct('gcc', "not found", 'clangTidy', "not found"), 'tidy', struct(), ...
    'externalIncludes', includeDirs(3:4), 'polyspaceLicensed', false);

[status, out] = shell("gcc --version");
if status == 0
    an.tools.gcc = firstLine(out);
end
strictFlags = "-std=c99 -Wall -Wextra -Wpedantic -Wconversion -Wshadow -Wundef -Wcast-qual";
relaxedFlags = "-std=c99 -Wall -Wextra -Wpedantic -Wundef";
objectFile = string(tempname) + ".o";
objectCleanup = onCleanup(@() deleteIfExists(objectFile));
for k = 1:numel(sources)
    an.compile(end + 1) = compileFile(fullfile(sources(k).folder, sources(k).name), "generated", strictFlags, includeFlags, objectFile); %#ok<AGROW>
end
for k = 1:numel(stubSources)
    an.compile(end + 1) = compileFile(fullfile(stubSources(k).folder, stubSources(k).name), "rte_stub", relaxedFlags, includeFlags, objectFile); %#ok<AGROW>
end

an.tidy = struct('available', false, 'version', "not found", 'exitCode', NaN, 'output', "", ...
    'findings', struct('file', {}, 'line', {}, 'check', {}, 'message', {}, 'approved', {}));
[status, out] = shell("clang-tidy --version");
if status == 0 && ~isempty(sources)
    an.tidy.available = true;
    version = regexp(out, 'LLVM version ([\d.]+)', 'tokens', 'once');
    an.tools.clangTidy = "LLVM " + string(version);
    an.tidy.version = an.tools.clangTidy;
    checks = "clang-analyzer-*,bugprone-*,cert-*";
    headerFilter = regexptranslate("escape", genDir) + "/(source|include)/.*";
    files = strjoin(quoted(string(fullfile({sources.folder}, {sources.name}))), " ");
    cmd = "clang-tidy --quiet --checks='" + checks + "' --header-filter='" + headerFilter + "' " + files + ...
        " -- " + strictFlags + " " + includeFlags;
    [status, out] = shell(cmd);
    an.tidy.exitCode = status;
    an.tidy.output = string(out);
    an.tidy.findings = parseTidy(string(out), genDir, approvals);
end

try
    an.polyspaceLicensed = license('test', 'Polyspace_Bug_Finder') == 1;
catch
    an.polyspaceLicensed = false;
end
end

function result = compileFile(file, role, flags, includeFlags, objectFile)
[status, out] = shell("gcc " + flags + " " + includeFlags + " -c " + quoted(file) + " -o " + quoted(objectFile));
[~, name, ext] = fileparts(file);
warningCount = numel(regexp(out, '\<warning:', 'match'));
result = struct('file', string(name) + string(ext), 'role', string(role), 'exitCode', status, 'output', string(out), ...
    'warnings', warningCount);
end

function findings = parseTidy(output, genDir, approvals)
findings = struct('file', {}, 'line', {}, 'check', {}, 'message', {}, 'approved', {});
tokens = regexp(output, '(?m)^(\S.*?):(\d+):\d+: (?:warning|error): (.*?) \[([^\]]+)\]$', 'tokens');
for k = 1:numel(tokens)
    t = tokens{k};
    [~, name, ext] = fileparts(t{1});
    approved = false;
    for a = approvals(:)'
        sameFile = ~isfield(a, 'file') || strlength(string(a.file)) == 0 || string(a.file) == string(name) + string(ext);
        if string(a.check) == string(t{4}) && sameFile
            approved = true;
        end
    end
    findings(end + 1) = struct('file', string(replace(t{1}, genDir + "/", "")), 'line', str2double(t{2}), ... %#ok<AGROW>
        'check', string(t{4}), 'message', string(t{3}), 'approved', approved);
end
end

function [status, out] = shell(cmd)
% Remove MATLAB's library path so system tools use their own libraries.
[status, out] = system("env -u LD_LIBRARY_PATH -u LD_PRELOAD " + cmd + " 2>&1");
end

function s = quoted(value)
s = '"' + string(value) + '"';
end

function line = firstLine(text)
parts = splitlines(string(strtrim(text)));
line = parts(1);
end

function deleteIfExists(file)
if isfile(file), delete(file); end
end
