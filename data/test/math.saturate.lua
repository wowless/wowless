local T, saturate = ...
local cases = {
  above = { args = { 2 }, want = 1 },
  below = { args = { -1 }, want = 0 },
  inside = { args = { 0.5 }, want = 0.5 },
  one = { args = { 1 }, want = 1 },
  zero = { args = { 0 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, saturate(unpack(case.args)))
  end
end
return tests
