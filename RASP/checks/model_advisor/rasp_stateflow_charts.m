function charts = rasp_stateflow_charts(modelName)
%RASP_STATEFLOW_CHARTS Stateflow charts that belong to the given loaded model.
all = sfroot().find('-isa', 'Stateflow.Chart');
keep = false(size(all));
for i = 1:numel(all)
    keep(i) = strcmp(all(i).Machine.Name, modelName);
end
charts = all(keep);
end
