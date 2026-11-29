% 05_fs_and_pwd.m - Working directory and file I/O
orig = pwd();
assert(ischar(orig) && ~isempty(orig), "pwd failed");

tmpf = fullfile(tempdir(), "oct_core_fs_test.txt");
fid = fopen(tmpf, "w");
assert(fid >= 0, "fopen write failed");
fprintf(fid, "hello_octave\n");
fclose(fid);

fid = fopen(tmpf, "r");
assert(fid >= 0, "fopen read failed");
line = fgetl(fid);
fclose(fid);
unlink(tmpf);
assert(strcmp(line, "hello_octave"), "file content mismatch");

disp("CORE_PASS:fs_and_pwd");
