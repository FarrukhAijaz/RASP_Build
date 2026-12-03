function s = read_arxml_summary(arxmlFolder, fileNames)
%READ_ARXML_SUMMARY Parse the generated ARXML files and summarise the AUTOSAR elements.
%   Files that are missing, empty or not well-formed are listed in s.badFiles.

s = struct('badFiles', strings(0), 'schemaLocation', "", 'components', strings(0), ...
    'receiverPorts', strings(0), 'senderPorts', strings(0), 'runnables', strings(0), ...
    'runnableSymbols', struct('name', {}, 'symbol', {}, 'path', {}), ...
    'initEvents', struct('name', {}, 'runnable', {}), ...
    'timingEvents', struct('name', {}, 'period', {}, 'runnable', {}), ...
    'interfaces', struct('name', {}, 'dataElements', {}), ...
    'implementationTypes', strings(0), ...
    'parameters', struct('name', {}, 'calibrationAccess', {}, 'initValue', {}));

for fileName = fileNames(:)'
    file = fullfile(arxmlFolder, fileName);
    info = dir(file);
    if isempty(info) || info.bytes == 0
        s.badFiles(end + 1) = fileName;
        continue;
    end
    try
        doc = xmlread(file);
    catch
        s.badFiles(end + 1) = fileName;
        continue;
    end
    root = doc.getDocumentElement();
    if s.schemaLocation == "" && root.hasAttribute("xsi:schemaLocation")
        s.schemaLocation = string(root.getAttribute("xsi:schemaLocation"));
    end
    s.components = [s.components, names_of(doc, "APPLICATION-SW-COMPONENT-TYPE")];
    s.receiverPorts = [s.receiverPorts, names_of(doc, "R-PORT-PROTOTYPE")];
    s.senderPorts = [s.senderPorts, names_of(doc, "P-PORT-PROTOTYPE")];
    s.runnables = [s.runnables, names_of(doc, "RUNNABLE-ENTITY")];
    s.implementationTypes = [s.implementationTypes, names_of(doc, "IMPLEMENTATION-DATA-TYPE")];

    nodes = doc.getElementsByTagName("RUNNABLE-ENTITY");
    for i = 0:nodes.getLength() - 1
        n = nodes.item(i);
        s.runnableSymbols(end + 1) = struct('name', short_name(n), ...
            'symbol', first_text(n, "SYMBOL"), 'path', element_path(n)); %#ok<AGROW>
    end

    nodes = doc.getElementsByTagName("INIT-EVENT");
    for i = 0:nodes.getLength() - 1
        n = nodes.item(i);
        s.initEvents(end + 1) = struct('name', short_name(n), ...
            'runnable', first_text(n, "START-ON-EVENT-REF")); %#ok<AGROW>
    end

    nodes = doc.getElementsByTagName("TIMING-EVENT");
    for i = 0:nodes.getLength() - 1
        n = nodes.item(i);
        s.timingEvents(end + 1) = struct('name', short_name(n), ...
            'period', str2double(first_text(n, "PERIOD")), 'runnable', first_text(n, "START-ON-EVENT-REF")); %#ok<AGROW>
    end

    nodes = doc.getElementsByTagName("SENDER-RECEIVER-INTERFACE");
    for i = 0:nodes.getLength() - 1
        n = nodes.item(i);
        s.interfaces(end + 1) = struct('name', short_name(n), ...
            'dataElements', {names_of(n, "VARIABLE-DATA-PROTOTYPE")}); %#ok<AGROW>
    end

    nodes = doc.getElementsByTagName("PARAMETER-DATA-PROTOTYPE");
    for i = 0:nodes.getLength() - 1
        n = nodes.item(i);
        s.parameters(end + 1) = struct('name', short_name(n), ...
            'calibrationAccess', first_text(n, "SW-CALIBRATION-ACCESS"), ...
            'initValue', str2double(first_text(n, "VALUE"))); %#ok<AGROW>
    end
end
end

function names = names_of(node, tag)
nodes = node.getElementsByTagName(tag);
names = strings(1, 0);
for i = 0:nodes.getLength() - 1
    names(end + 1) = short_name(nodes.item(i)); %#ok<AGROW>
end
end

function name = short_name(node)
% SHORT-NAME among the direct children (nested elements have their own).
name = "";
child = node.getFirstChild();
while ~isempty(child)
    if child.getNodeType() == 1 && strcmp(char(child.getNodeName()), 'SHORT-NAME')
        name = string(char(child.getTextContent()));
        return;
    end
    child = child.getNextSibling();
end
end

function path = element_path(node)
parts = strings(1, 0);
while ~isempty(node)
    name = short_name(node);
    if name ~= ""
        parts = [name, parts]; %#ok<AGROW>
    end
    node = node.getParentNode();
end
path = "/" + strjoin(parts, "/");
end

function text = first_text(node, tag)
nodes = node.getElementsByTagName(tag);
text = "";
if nodes.getLength() > 0
    text = strtrim(string(char(nodes.item(0).getTextContent())));
end
end
