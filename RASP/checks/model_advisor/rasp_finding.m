function f = rasp_finding(status, message, recommendation)
%RASP_FINDING One result line of a RASP check.
%   status is "pass", "info", "warning" or "fail".
if nargin < 3, recommendation = ""; end
f = struct('status', string(status), 'message', string(message), 'recommendation', string(recommendation));
end
