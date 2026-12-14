local T, contains = ...
local cases = {
  absent = { args = { 'hello', 'world' }, want = false },
  ['case sensitive'] = { args = { 'Hello', 'hello' }, want = false },
  ['empty substring'] = { args = { 'hello', '' }, want = true },
  ['literal dot'] = { args = { 'a.b.c', '.' }, want = true },
  ['literal percent'] = { args = { 'a.b.c', '%' }, want = false },
  present = { args = { 'hello world', 'o w' }, want = true },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, contains(unpack(case.args)))
  end
end
return tests
