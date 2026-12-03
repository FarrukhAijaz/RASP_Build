function h = file_sha256(file)
%FILE_SHA256 SHA-256 of a file's bytes, as lower-case hex.
fid = fopen(file, "r");
cleaner = onCleanup(@() fclose(fid));
bytes = fread(fid, Inf, "*uint8");
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
h = lower(sprintf('%02x', typecast(md.digest(), 'uint8')));
end
