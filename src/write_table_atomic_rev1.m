function write_table_atomic_rev1(t, file)
%write_table_atomic_rev1  Write a table so readers never see a partial file.
%
%   write_table_atomic_rev1(t, file) writes t with writetable to a
%   temporary name in the same folder and moves it into place atomically,
%   so a stage that picks up the file never reads a half-written one.
%
%   Built-ins: writetable, java.nio.file.Files.move with ATOMIC_MOVE
%   (movefile isn't atomic).

arguments
    t table
    file (1, 1) string
end
[folder, name, ext] = fileparts(file);
if folder ~= "" && ~isfolder(folder)
    mkdir(folder);
end
tmp = fullfile(folder, name + ".part_" + string(randi(1e9)) + ext);
writetable(t, tmp);
copt = javaArray("java.nio.file.CopyOption", 2);
copt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
copt(2) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
java.nio.file.Files.move(java.io.File(char(tmp)).toPath(), java.io.File(char(file)).toPath(), copt);
end
