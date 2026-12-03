function info = create_model_harness(modelFile, harnessName, harnessDir)
%CREATE_MODEL_HARNESS Create the external test harness for the model, replacing an old one.
%   The harness is saved as its own file in harnessDir, so the model file is not modified.
%   Sources are Inport blocks and sinks are Outport blocks, which lets the Test Manager
%   drive the harness with external inputs mapped by port order.

[modelFolder, modelName] = fileparts(modelFile);
if ~isfolder(harnessDir), mkdir(harnessDir); end
load_system(modelFile);
existing = sltest.harness.find(modelName, "Name", harnessName);
if ~isempty(existing)
    sltest.harness.delete(modelName, harnessName);
end
harnessFile = fullfile(harnessDir, harnessName + ".slx");
if isfile(harnessFile), delete(harnessFile); end
sltest.harness.create(modelName, "Name", char(harnessName), "Source", "Inport", "Sink", "Outport", ...
    "VerificationMode", "Normal", "SaveExternally", true, "HarnessPath", char(harnessDir));
info = struct('name', harnessName, 'owner', string(modelName), 'file', string(harnessFile), ...
    'registry', string(fullfile(modelFolder, modelName + "_harnessInfo.xml")));
end
