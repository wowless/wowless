local T, startswith = ...
local cases = {
  ['case sensitive'] = { args = { 'hello/world', 'Hello' }, want = false },
  ['empty prefix'] = { args = { 'hello', '' }, want = true },
  equal = { args = { 'hello', 'hello' }, want = true },
  ['longer prefix'] = { args = { 'he', 'hello' }, want = false },
  mismatch = { args = { 'hello/world', 'world' }, want = false },
  prefix = { args = { 'hello/world', 'hello' }, want = true },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, startswith(unpack(case.args)))
  end
end
return tests
