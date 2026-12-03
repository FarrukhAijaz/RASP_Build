function linkSet = find_model_link_set(modelName)
%FIND_MODEL_LINK_SET Return the loaded Simulink Requirements link set of a model, or [].
linkSet = [];
loaded = slreq.find("type", "LinkSet");
for i = 1:numel(loaded)
    [~, name] = fileparts(char(loaded(i).Filename));
    if startsWith(string(name), string(modelName) + "~")
        linkSet = loaded(i);
        return
    end
end
end
