% 02_sparse_ode.m - Sparse matrices and lsode
S = speye(5) * 2;
assert(issparse(S), "speye not sparse");
assert(full(trace(S)) == 10, "sparse trace failed");

f = @(x, t) -x;
t = [0, 1];
y = lsode(f, 1, t);
assert(abs(y(end) - exp(-1)) < 1e-6, "lsode failed");

disp("CORE_PASS:sparse_ode");
