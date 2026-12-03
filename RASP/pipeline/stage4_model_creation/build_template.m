function templatePath = build_template(repoRoot, templateVersion)
%BUILD_TEMPLATE Author the approved RASP Simulink model template.
%   The template carries the elements Script.md Stage 4 requires to be fixed
%   outside the generator: configuration set, hierarchy placeholder, naming
%   annotations, AUTOSAR placeholder and test-harness placeholder.
%
%   Run:
%     matlab -batch "addpath('pipeline/stage4_model_creation'); build_template"

arguments
    repoRoot (1,1) string = string(fileparts(fileparts(fileparts(mfilename('fullpath')))))
    templateVersion (1,1) string = "v0.1.0"
end

templateName = "rasp_model_template";
templateDir = fullfile(repoRoot, "model", "template");
templatePath = fullfile(templateDir, templateName + "_" + replace(templateVersion, ".", "_") + ".slx");

if bdIsLoaded(templateName)
    close_system(templateName, 0);
end
new_system(templateName);
cleanupModel = onCleanup(@() closeIfLoaded(templateName));

% Configuration set: fixed-step discrete, strict connectivity diagnostics,
% Embedded Coder target. AUTOSAR-specific settings are applied in Stage 6.
cs = getActiveConfigSet(templateName);
set_param(cs, "SolverType", "Fixed-step");
set_param(cs, "Solver", "FixedStepDiscrete");
set_param(cs, "FixedStep", "0.01");
set_param(cs, "SystemTargetFile", "ert.tlc");
set_param(cs, "UnconnectedInputMsg", "error");
set_param(cs, "UnconnectedOutputMsg", "error");
set_param(cs, "UnconnectedLineMsg", "error");
set_param(cs, "AlgebraicLoopMsg", "error");
set_param(cs, "SignalNamingRule", "None");

set_param(templateName, "Description", "RASP model template " + templateVersion);

% Hierarchy placeholder: one atomic component subsystem that the generator
% renames and populates.
componentPath = templateName + "/Component";
add_block("simulink/Ports & Subsystems/Subsystem", componentPath, "Position", [200 100 360 200]);
set_param(componentPath, "TreatAsAtomicUnit", "on");
delete_line(componentPath, "In1/1", "Out1/1");
delete_block(componentPath + "/In1");
delete_block(componentPath + "/Out1");

addNote(templateName, "RASP model template " + templateVersion + ...
    newline + "Naming: preserve upstream signal prefixes (IACCM_, IP_). Component, block and signal names are applied by the generator." ...
    + newline + "Requirement IDs are recorded in block descriptions and annotations.", [30 20]);
addNote(templateName, "AUTOSAR placeholder: Classic Platform configuration is applied in Stage 6.", [30 260]);
addNote(templateName, "Test harness placeholder: harnesses are created in Stage 9 under model/harnesses.", [30 300]);

save_system(templateName, templatePath);
fprintf("Template written: %s\n", templatePath);
end

function addNote(model, text, position)
annotation = Simulink.Annotation(char(model), char(text));
annotation.Position = position;
end

function closeIfLoaded(name)
if bdIsLoaded(name)
    close_system(name, 0);
end
end
