function catalog = rasp_load_catalog()
%RASP_LOAD_CATALOG Read the RASP check catalog and attach the check group policy.
%   catalog.checks has one row per check with its group severity ("mandatory" or
%   "warning") taken from checkPolicy.checkGroups in pipeline/pipeline_config.json.
checkDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(fileparts(checkDir));
catalog = jsondecode(fileread(fullfile(checkDir, 'rasp_check_catalog.json')));
config = jsondecode(fileread(fullfile(repoRoot, 'pipeline', 'pipeline_config.json')));
catalog.policy = config.checkPolicy.checkGroups;
for i = 1:numel(catalog.checks)
    group = catalog.checks(i).group;
    if ~isfield(catalog.policy, group)
        error('RASP:UnknownCheckGroup', 'Check %s uses group %s, which is not in checkPolicy.checkGroups.', ...
            catalog.checks(i).id, group);
    end
    catalog.checks(i).severity = catalog.policy.(group);
end
end
