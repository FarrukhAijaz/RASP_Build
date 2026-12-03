function h = rasp_content_sha256(file)
%RASP_CONTENT_SHA256 SHA-256 of an ARXML file without its generation time and element UUIDs.
%   The code generator stamps "XML source code generated on" into every file and gives
%   elements UUIDs that change between builds. Two builds of the same model differ
%   only in those values.
lines = splitlines(string(fileread(file)));
lines(startsWith(strtrim(lines), "XML source code generated on")) = [];
text = regexprep(strjoin(lines, newline), ' UUID="[^"]*"', '');
bytes = unicode2native(char(text), 'UTF-8');
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(typecast(bytes, 'int8'));
h = lower(sprintf('%02x', typecast(md.digest(), 'uint8')));
end
