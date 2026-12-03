function build = rasp_build_arxml(modelFile)
%RASP_BUILD_ARXML Generate ARXML from the model in a temporary folder.
%   Used by the codegen reproducibility check. The model file is never modified
%   and the build products are deleted before returning.
[~, modelName] = fileparts(char(modelFile));
build = struct('ok', false, 'message', "", 'files', strings(0), 'sha256', strings(0), 'contentSha256', strings(0));
oldDir = pwd;
buildDir = tempname;
mkdir(buildDir);
cleanup = onCleanup(@() cleanupBuild(oldDir, buildDir, modelName));
cd(buildDir);
try
    load_system(char(modelFile));
    evalc("slbuild(modelName)");
    rtwDir = fullfile(buildDir, [modelName '_autosar_rtw']);
    for f = dir(fullfile(rtwDir, '*.arxml'))'
        build.files(end + 1) = string(f.name);
        build.sha256(end + 1) = string(file_sha256(fullfile(f.folder, f.name)));
        build.contentSha256(end + 1) = string(rasp_content_sha256(fullfile(f.folder, f.name)));
    end
    build.ok = ~isempty(build.files);
    if ~build.ok, build.message = "The build produced no ARXML files."; end
catch err
    build.message = string(err.message);
end
end

function cleanupBuild(oldDir, buildDir, modelName)
cd(oldDir);
if bdIsLoaded(modelName), close_system(modelName, 0); end
if isfolder(buildDir), rmdir(buildDir, 's'); end
end
