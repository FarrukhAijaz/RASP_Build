function out = finalize_sil_diagnostics(out)
%FINALIZE_SIL_DIAGNOSTICS Keep host scope and operating policies separate from findings.
out.information = [ ...
    "Stage 12 executes the complete requirements-based test suite with scope ALL.", ...
    "SIL code is compared with Stage 11 after comment/whitespace normalization; ARXML export UUIDs alone are excluded.", ...
    "Integer/boolean outputs use absolute tolerance 0; timestamps allow 1e-9 seconds for representation.", ...
    "Requirement verification is derived from executed linked tests and is not written back to the requirement set."];
out.limitations = [ ...
    "Host SIL is not production ECU or scheduling qualification; the saved production hardware setting remains unchanged.", ...
    "MathWorks SIL wrappers and stub RTE/BSW provide the host interface; production RTE/BSW integration is not tested."];
out.assumptions = strings(0);
if isfield(out.config, 'hostProfileDeclared') && out.config.hostProfileDeclared
    out.information(end + 1) = "Explicit host-validation profile '" + out.config.hostProfileId + ...
        "' selects " + out.config.silHardware + " in memory only (saved model: " + out.config.savedHardware + ").";
end
% Captured non-plugin runtime warnings remain actionable even when tests pass.
text = erase(string(filter_unrelated_plugin_warnings(out.buildLog)), char(8));
titles = regexp(char(text), '(?m)^[ \t]*\[?Warning:[ \t]*([^\r\n]*)', 'tokens');
for k = 1:numel(titles)
    out.warnings(end + 1) = "SIL runtime: " + strtrim(string(titles{k}{1}));
end
out.warnings = unique(out.warnings, 'stable');
out.status = diagnostic_status(out.errors, out.warnings);
end
