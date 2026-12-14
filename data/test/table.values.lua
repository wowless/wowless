local T, values = ...
local cases = {
  array = { t = { 'a', 'b', 'c' }, want = { 'a', 'b', 'c' } },
  empty = { t = {}, want = {} },
  hash = { t = { x = 'a', y = 'b' }, want = { 'a', 'b' } },
  mixed = { t = { 'a', named = 'b', [10] = 'c' }, want = { 'a', 'b', 'c' } },
}
local tests = {
  ['new table'] = function()
    local t = { 'a' }
    T.assertEquals(false, values(t) == t)
  end,
}
for name, case in pairs(cases) do
  tests[name] = function()
    local v = T.retn(1, values(case.t))
    table.sort(v)
    return T.assertRecursivelyEqual(case.want, v)
  end
end
return tests
