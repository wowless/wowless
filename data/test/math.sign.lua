local T, sign = ...
local cases = {
  fraction = { args = { 0.25 }, want = 1 },
  ['negative inf'] = { args = { -math.huge }, want = -1 },
  negative = { args = { -5 }, want = -1 },
  positive = { args = { 5 }, want = 1 },
  zero = { args = { 0 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, sign(unpack(case.args)))
  end
end
return tests
