% 01_basic_math.m - Core linear algebra, eig, svd, fft
A = [4, 1; 2, 3];
d = sort(eig(A));
assert(max(abs(d - [2; 5])) < 1e-10, "eig failed");

[U, S, V] = svd(A);
assert(max(max(abs(U * S * V' - A))) < 1e-10, "svd failed");

x = [1, 0, -1, 0];
y = fft(x);
assert(max(abs(y - [0, 2, 0, 2])) < 1e-10, "fft failed");

disp("CORE_PASS:basic_math");
