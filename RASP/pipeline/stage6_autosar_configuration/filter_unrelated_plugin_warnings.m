function text = filter_unrelated_plugin_warnings(text)
%FILTER_UNRELATED_PLUGIN_WARNINGS Remove only allowlisted unused plugin diagnostics.
%   The same policy is used by the supervisor's streaming log filter. Other
%   warnings and errors are preserved, including model requirement-link failures.

repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
policy = jsondecode(fileread(fullfile(repoRoot, 'agents', 'runtime', 'plugin-warning-policy.json')));
text = regexprep(text, ['(?m)' policy.pattern], '');
end
