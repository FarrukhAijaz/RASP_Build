function tf = is_link_required(element)
%IS_LINK_REQUIRED True for manifest elements that must carry a requirement link.
%   Components, interface ports, states and transitions are linked individually.
%   Inner blocks are covered by their parent component, and dictionary parameters
%   are traced through the manifest because they have no Simulink SID.
tf = any(string(element.kind) == ["component", "interface_input", "interface_output", "state", "transition"]) ...
    && ~isempty(element.sid);
end
