function status = diagnostic_status(errors, warnings)
%DIAGNOSTIC_STATUS Derive a gate decision from errors and actionable warnings only.
%   Informational policies and delivery limitations do not authorize warning acceptance.
if ~isempty(errors)
    status = "FAILED";
elseif ~isempty(warnings)
    status = "WARNING";
else
    status = "PASSED";
end
end
