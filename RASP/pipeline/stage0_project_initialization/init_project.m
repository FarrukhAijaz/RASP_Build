% init_project.m
% Creates (or opens) the RASP MATLAB Project at the repository root.
%
% Run once per machine, e.g.:
%   matlab -batch "run('pipeline/stage0_project_initialization/init_project.m')"

thisFile = mfilename('fullpath');
stageDir = fileparts(thisFile);
pipelineDir = fileparts(stageDir);
repoRoot = fileparts(pipelineDir);

requiredRelease = "R2024b";
actualRelease = "R" + string(version('-release'));
if actualRelease ~= requiredRelease
    warning("init_project:releaseMismatch", ...
        "Running MATLAB %s, but RASP is locked to %s (see pipeline/pipeline_config.json). Continuing anyway.", ...
        actualRelease, requiredRelease);
end

prjMarker = fullfile(repoRoot, "resources", "project");
if isfolder(prjMarker)
    prj = openProject(repoRoot);
    fprintf("Opened existing MATLAB Project '%s' at %s\n", prj.Name, repoRoot);
else
    prj = matlab.project.createProject(repoRoot);
    try
        prj.Name = "RASP";
    catch projectRenameError
        warning("init_project:renameFailed", ...
            "Could not set project Name to 'RASP' (%s); keeping default name '%s'.", ...
            projectRenameError.message, prj.Name);
    end
    fprintf("Created MATLAB Project '%s' at %s\n", prj.Name, repoRoot);
end

clear thisFile stageDir pipelineDir requiredRelease actualRelease prjMarker projectRenameError
