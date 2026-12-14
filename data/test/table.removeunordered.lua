local T, removeunordered = ...
local cases = {
  ['default index'] = { t = { 'a', 'b', 'c', 'd' }, want = 'd', after = { 'a', 'b', 'c' } },
  empty = { t = {}, after = {} },
  first = { t = { 'a', 'b', 'c', 'd' }, index = 1, want = 'a', after = { 'd', 'b', 'c' } },
  last = { t = { 'a', 'b', 'c', 'd' }, index = 4, want = 'd', after = { 'a', 'b', 'c' } },
  middle = { t = { 'a', 'b', 'c', 'd' }, index = 2, want = 'b', after = { 'a', 'd', 'c' } },
  ['past the end'] = { t = { 'a', 'b' }, index = 3, after = { 'a', 'b' } },
  zero = { t = { 'a', 'b' }, index = 0, after = { 'a', 'b' } },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    local t = case.t
    T.check1(case.want, removeunordered(t, case.index))
    return T.assertRecursivelyEqual(case.after, t)
  end
end
return tests
