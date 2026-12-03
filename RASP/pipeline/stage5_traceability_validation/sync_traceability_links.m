function summary = sync_traceability_links(modelFile, elements, reqSetPath, requirements, allowRefresh)
%SYNC_TRACEABILITY_LINKS Create the Simulink Requirements links for the model.
%   Adds an "Implement" link from every link-required model element to each
%   requirement named in the Stage 4 manifest. Existing links are kept. Links
%   whose recorded requirement hash is out of date are refreshed only when
%   allowRefresh is true (the model was regenerated for the current
%   requirements). Links that are not expected are never removed here; the
%   validator reports them as orphans.
%   requirements: struct array with RequirementID, Title, Description.

[~, modelName] = fileparts(modelFile);
load_system(modelFile);
reqSet = slreq.load(reqSetPath);

hashes = containers.Map('KeyType', 'char', 'ValueType', 'char');
for i = 1:numel(requirements)
    hashes(char(requirements(i).RequirementID)) = content_hash( ...
        string(requirements(i).Title) + "|" + string(requirements(i).Description));
end

existing = containers.Map('KeyType', 'char', 'ValueType', 'any');
linkSet = find_model_link_set(modelName);
if ~isempty(linkSet)
    links = linkSet.getLinks();
    for i = 1:numel(links)
        existing(linkKey(modelName, links(i))) = links(i);
    end
end

created = 0;
refreshed = 0;
for i = 1:numel(elements)
    if ~is_link_required(elements(i))
        continue
    end
    handle = Simulink.ID.getHandle(elements(i).sid);
    for reqId = string(elements(i).requirements(:))'
        key = char(string(elements(i).sid) + "|" + reqId);
        if ~hashes.isKey(char(reqId))
            continue
        end
        marker = "reqHash=" + hashes(char(reqId));
        if existing.isKey(key)
            link = existing(key);
            if ~strcmp(string(link.Description), marker) && allowRefresh
                link.Description = char(marker);
                refreshed = refreshed + 1;
            end
        else
            req = find(reqSet, "Type", "Requirement", "Id", char(reqId));
            if isempty(req)
                continue
            end
            link = slreq.createLink(handle, req(1));
            link.Type = "Implement";
            link.Description = char(marker);
            created = created + 1;
        end
    end
end

linkSet = find_model_link_set(modelName);
if ~isempty(linkSet)
    linkSet.save();
end
summary = struct('created', created, 'refreshed', refreshed);
end

function key = linkKey(modelName, link)
src = link.source;
dst = link.destination;
key = char(string(modelName) + string(src.id) + "|" + string(dst.id));
end
