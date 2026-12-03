function sl_customization(cm)
%SL_CUSTOMIZATION Register the RASP custom Model Advisor checks and check groups.
%   The checks are defined in rasp_check_catalog.json; each callback delegates to
%   rasp_ma_callback, which runs the evaluator named in the catalog.
cm.addModelAdvisorCheckFcn(@defineRaspChecks);
end

function recs = defineRaspChecks()
catalog = rasp_load_catalog();
recs = cell(1, numel(catalog.checks));
for i = 1:numel(catalog.checks)
    entry = catalog.checks(i);
    id = char(entry.id);
    check = ModelAdvisor.Check(id);
    check.Title = char(entry.title);
    check.TitleTips = char(entry.description);
    check.Group = 'RASP';
    check.CallbackContext = 'None';
    check.CallbackStyle = 'StyleOne';
    check.setCallbackFcn(@(system) rasp_ma_callback(system, id), 'None', 'StyleOne');
    check.Visible = true;
    check.Enable = true;
    check.Value = true;
    recs{i} = check;
end

root = ModelAdvisor.Root;
groups = unique(string({catalog.checks.group}), 'stable');
for g = groups
    factoryGroup = ModelAdvisor.FactoryGroup("rasp.group." + g);
    factoryGroup.DisplayName = char("RASP " + g + " (" + catalog.policy.(g) + ")");
    factoryGroup.Description = char("RASP check group " + g);
    for id = string({catalog.checks(string({catalog.checks.group}) == g).id})
        factoryGroup.addCheck(char(id));
    end
    root.publish(factoryGroup);
end
end
