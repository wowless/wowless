local T, remap = ...
local cases = {
  extrapolate = { args = { 15, 0, 10, 20, 40 }, want = 50 },
  inside = { args = { 5, 0, 10, 20, 40 }, want = 30 },
  ['reversed destination'] = { args = { 0, 0, 10, 40, 20 }, want = 40 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, remap(unpack(case.args)))
  end
end
return tests
