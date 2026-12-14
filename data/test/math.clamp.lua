local T, clamp = ...
local cases = {
  above = { args = { 15, 0, 10 }, want = 10 },
  below = { args = { -5, 0, 10 }, want = 0 },
  inside = { args = { 5, 0, 10 }, want = 5 },
  ['minimum exceeds maximum'] = { args = { 0, 100, 50 }, want = 50 },
  ['on minimum'] = { args = { 0, 0, 10 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, clamp(unpack(case.args)))
  end
end
return tests
