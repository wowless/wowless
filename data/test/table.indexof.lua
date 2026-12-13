local T, indexof = ...
local cases = {
  absent = { t = { 'a', 'b' }, value = 'c' },
  empty = { t = {}, value = 'a' },
  first = { t = { 'a', 'b', 'a' }, value = 'a', want = 1 },
  ['hash part'] = { t = { key = 'a' }, value = 'a' },
  ['past a hole'] = { t = { 'a', nil, 'c' }, value = 'c' },
  second = { t = { 'a', 'b', 'a' }, value = 'b', want = 2 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, indexof(case.t, case.value))
  end
end
return tests
