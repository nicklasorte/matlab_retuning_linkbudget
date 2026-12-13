function k = piece_file_key_rev1(rx_key)
%piece_file_key_rev1  File-safe name (16 hex characters) for a receiver piece key.
%
%   k = piece_file_key_rev1(rx_key) hashes the receiver key string
%   ("lat,lon,height") so piece and claim files have short, safe names.
%
%   Built-ins: stage_hash_rev1 (SHA-256), extractBefore.

arguments
    rx_key string
end
k = strings(size(rx_key));
for i = 1:numel(rx_key)
    k(i) = extractBefore(stage_hash_rev1(rx_key(i)), 17);
end
end
