local T, isempty = ...
local cases = {
  array = { t = { 1 }, want = false },
  empty = { t = {}, want = true },
  ['false value'] = { t = { key = false }, want = false },
  ['zero key'] = { t = { [0] = 1 }, want = false },
}
local tests = {
  emptied = function()
    local t = { key = 1 }
    t.key = nil
    return T.match(1, true, isempty(t))
  end,
}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, isempty(case.t))
  end
end
return tests
