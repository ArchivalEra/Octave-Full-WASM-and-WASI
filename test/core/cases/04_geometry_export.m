% 04_geometry_export.m - Headless figure/axes geometry data
hf = figure("visible", "off");
x = 0:0.5:2;
y = x .^ 2;
hp = plot(x, y);
title("test_plot");
xlim([0, 2]);
ylim([0, 4]);

ax = gca();
assert(isequal(get(ax, "xlim"), [0, 2]), "xlim mismatch");
assert(isequal(get(ax, "ylim"), [0, 4]), "ylim mismatch");
assert(isequal(get(hp, "xdata"), x), "line xdata mismatch");
assert(isequal(get(hp, "ydata"), y), "line ydata mismatch");
close(hf);

disp("CORE_PASS:geometry_export");
