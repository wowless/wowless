local T, isinf = ...
local cases = {
  finite = { args = { 1 }, want = false },
  inf = { args = { math.huge }, want = true },
  nan = { args = { math.huge - math.huge }, want = false },
  ['negative inf'] = { args = { -math.huge }, want = true },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, isinf(unpack(case.args)))
  end
end
return tests
