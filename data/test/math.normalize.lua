local T, normalize = ...
local cases = {
  below = { args = { 5, 10, 20 }, want = -0.5 },
  inside = { args = { 15, 10, 20 }, want = 0.5 },
  maximum = { args = { 20, 10, 20 }, want = 1 },
  minimum = { args = { 10, 10, 20 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, normalize(unpack(case.args)))
  end
end
return tests
