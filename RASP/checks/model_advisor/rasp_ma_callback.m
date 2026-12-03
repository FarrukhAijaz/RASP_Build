function result = rasp_ma_callback(system, checkId)
%RASP_MA_CALLBACK Model Advisor callback shared by all RASP checks.
%   Runs the evaluator named in the catalog with the run context that the Stage 7
%   runner stored in the root appdata, records the findings for the machine-readable
%   result file and reports the status to Model Advisor. A failed finding fails a
%   mandatory group and only warns in a warning group.
ctx = getappdata(0, 'RASP_MA_CONTEXT');
if isempty(ctx)
    error('RASP:NoContext', 'RASP Model Advisor context is not set; run the checks through Stage 7.');
end
entry = ctx.catalog.checks(strcmp({ctx.catalog.checks.id}, checkId));
try
    findings = feval(entry.evaluator, ctx, checkId);
catch err
    findings = rasp_finding("fail", "The check could not be evaluated: " + string(err.message), ...
        "Fix the check inputs or the model so that the check can run.");
end

statuses = [findings.status];
if any(statuses == "fail") && entry.severity == "mandatory"
    outcome = "fail";
elseif any(statuses == "fail") || any(statuses == "warning")
    outcome = "warning";
else
    outcome = "pass";
end
ctx.results(checkId) = struct('id', checkId, 'group', entry.group, 'severity', entry.severity, ...
    'title', entry.title, 'outcome', outcome, 'findings', findings);

ma = Simulink.ModelAdvisor.getModelAdvisor(system);
switch outcome
    case "pass"
        ma.setCheckResultStatus(true);
    case "warning"
        ma.setCheckResultStatus(false);
        ma.setCheckErrorSeverity(0);
    case "fail"
        ma.setCheckResultStatus(false);
        ma.setCheckErrorSeverity(1);
end

result = {};
for f = findings(:)'
    label = upper(f.status);
    style = {'pass'};
    if f.status == "warning", style = {'warn'}; end
    if f.status == "fail", style = {'fail'}; end
    result{end + 1} = ModelAdvisor.Text(char(label + ": "), [style, {'bold'}]); %#ok<AGROW>
    result{end + 1} = ModelAdvisor.Text(char(f.message)); %#ok<AGROW>
    result{end + 1} = ModelAdvisor.LineBreak; %#ok<AGROW>
    if strlength(f.recommendation) > 0 && f.status ~= "pass"
        result{end + 1} = ModelAdvisor.Text(char("Recommended action: " + f.recommendation), {'italic'}); %#ok<AGROW>
        result{end + 1} = ModelAdvisor.LineBreak; %#ok<AGROW>
    end
end
end
