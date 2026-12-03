function h = content_hash(text)
%CONTENT_HASH SHA-256 of a text, matching the Stage 3 requirement content hash.
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(unicode2native(char(text), 'UTF-8'));
h = lower(sprintf('%02x', typecast(md.digest(), 'uint8')));
end
