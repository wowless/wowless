local T, wrap = ...
local cases = {
  above = { args = { 370, 0, 360 }, want = 10 },
  below = { args = { -10, 0, 360 }, want = 350 },
  ['empty range'] = { args = { 7, 7, 7 }, want = 7 },
  inside = { args = { 10, 0, 360 }, want = 10 },
  maximum = { args = { 360, 0, 360 }, want = 0 },
  offset = { args = { 12, 5, 10 }, want = 7 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, wrap(unpack(case.args)))
  end
end
return tests
