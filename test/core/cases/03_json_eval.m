% 03_json_eval.m - Structured JSON encoding & error recovery
s = struct("ok", true, "val", [1, 2, 3]);
j = jsonencode(s);
assert(ischar(j) && ~isempty(strfind(j, "val")), "jsonencode failed");

caught = false;
try
  error("expected_test_error");
catch err
  caught = ~isempty(strfind(err.message, "expected_test_error"));
end_try_catch
assert(caught, "try/catch error recovery failed");

disp("CORE_PASS:json_eval");
