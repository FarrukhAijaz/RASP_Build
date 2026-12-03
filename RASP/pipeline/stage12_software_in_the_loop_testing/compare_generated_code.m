function rows = compare_generated_code(silBuildDir, packageDir)
%COMPARE_GENERATED_CODE Compare the code built for SIL with the Stage 11 code package, ignoring comments.
%   Every C source, header and ARXML file of the Stage 11 package is looked up by name in the SIL build
%   folder. Comments and white space are removed first because they carry timestamps, the hardware
%   description and requirement annotations that do not change the compiled behaviour.

rows = struct('file', {}, 'status', {}, 'detail', {});
groups = {"source", "*.c"; "include", "*.h"; "arxml", "*.arxml"};
for g = 1:size(groups, 1)
    listing = dir(fullfile(packageDir, groups{g, 1}, groups{g, 2}));
    for k = 1:numel(listing)
        name = string(listing(k).name);
        packaged = fullfile(listing(k).folder, listing(k).name);
        built = fullfile(silBuildDir, listing(k).name);
        rel = groups{g, 1} + "/" + name;
        if ~isfile(built)
            rows(end + 1) = struct('file', rel, 'status', "MISSING", 'detail', "Not found in the SIL build folder."); %#ok<AGROW>
            continue;
        end
        a = normalize(fileread(packaged), name);
        b = normalize(fileread(built), name);
        if strcmp(a, b)
            rows(end + 1) = struct('file', rel, 'status', "IDENTICAL", 'detail', "Equal after comment/whitespace normalization (ARXML export UUIDs excluded)."); %#ok<AGROW>
        else
            rows(end + 1) = struct('file', rel, 'status', "DIFFERENT", 'detail', firstDifference(a, b)); %#ok<AGROW>
        end
    end
end
end

function t = normalize(text, name)
if endsWith(name, ".arxml")
    t = regexprep(text, '<!--.*?-->', '');
    % Export UUIDs are regenerated; AUTOSAR references use the retained element paths.
    t = regexprep(t, '\s+UUID="[^"]*"', '');
else
    t = regexprep(text, '/\*.*?\*/', '');
    t = regexprep(t, '//[^\n]*', '');
end
t = strtrim(regexprep(t, '\s+', ' '));
end

function d = firstDifference(a, b)
n = min(numel(a), numel(b));
idx = find(a(1:n) ~= b(1:n), 1);
if isempty(idx), idx = n + 1; end
lo = max(1, idx - 30);
d = "First difference at normalized offset " + idx + ": packaged '" + string(a(lo:min(numel(a), idx + 30))) + ...
    "' versus built '" + string(b(lo:min(numel(b), idx + 30))) + "'.";
end
