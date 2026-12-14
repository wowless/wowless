local T, round = ...
local cases = {
  down = { args = { 1.4 }, want = 1 },
  ['decimal places'] = { args = { 1.25, 1 }, want = 1.3 },
  ['half away from zero'] = { args = { 1.5 }, want = 2 },
  ['negative decimal places'] = { args = { 125, -1 }, want = 130 },
  ['negative half away from zero'] = { args = { -1.5 }, want = -2 },
  zero = { args = { 0 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, round(unpack(case.args)))
  end
end
return tests
