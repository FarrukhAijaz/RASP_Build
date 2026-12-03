function findings = rasp_findings_from_problems(problems, passMessage, recommendation, failStatus)
%RASP_FINDINGS_FROM_PROBLEMS One "pass" finding when there are no problems, else one finding per problem.
if nargin < 4, failStatus = "fail"; end
problems = string(problems(:))';
if isempty(problems)
    findings = rasp_finding("pass", passMessage);
else
    findings = arrayfun(@(p) rasp_finding(failStatus, p, recommendation), problems);
end
end
