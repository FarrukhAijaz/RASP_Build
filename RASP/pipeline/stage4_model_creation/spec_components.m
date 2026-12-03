function components = spec_components(spec)
%SPEC_COMPONENTS Return the spec components as a cell array of structs.
%   jsondecode yields a struct array when all components share the same
%   fields and a cell array otherwise; callers need one shape.
components = spec.components;
if ~iscell(components)
    components = num2cell(components);
end
components = components(:)';
end
