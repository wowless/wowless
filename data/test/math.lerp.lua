local T, lerp = ...
local cases = {
  ['end'] = { args = { 10, 20, 1 }, want = 20 },
  extrapolate = { args = { 10, 20, 2 }, want = 30 },
  inside = { args = { 10, 20, 0.25 }, want = 12.5 },
  reversed = { args = { 20, 10, 0.5 }, want = 15 },
  start = { args = { 10, 20, 0 }, want = 10 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, lerp(unpack(case.args)))
  end
end
return tests
