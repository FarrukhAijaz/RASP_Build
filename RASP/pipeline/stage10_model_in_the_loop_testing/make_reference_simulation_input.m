function input = make_reference_simulation_input(modelName, dataset, stopTime, simulationMode)
%MAKE_REFERENCE_SIMULATION_INPUT Supply the Dataset directly, without a global workspace variable.
%   An empty mode preserves the harness model's configured simulation mode.
validateattributes(stopTime, {'numeric'}, {'scalar', 'real', 'finite', 'nonnegative'});
assert(isa(dataset, 'Simulink.SimulationData.Dataset') && isscalar(dataset) && dataset.numElements > 0, ...
    'RASP:ReferenceInput', 'Reference simulation requires a nonempty scalar input Dataset.');
input = Simulink.SimulationInput(char(modelName));
if strlength(string(simulationMode)) > 0
    input = input.setModelParameter('SimulationMode', char(simulationMode));
end
input = input.setModelParameter('StopTime', sprintf('%.6f', stopTime), ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset');
input = input.setExternalInput(dataset);
end
