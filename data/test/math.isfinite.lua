local T, isfinite = ...
local cases = {
  finite = { args = { 1 }, want = true },
  inf = { args = { math.huge }, want = false },
  nan = { args = { math.huge - math.huge }, want = false },
  ['negative inf'] = { args = { -math.huge }, want = false },
  zero = { args = { 0 }, want = true },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, isfinite(unpack(case.args)))
  end
end
return tests
