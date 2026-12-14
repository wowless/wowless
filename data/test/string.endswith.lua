local T, endswith = ...
local cases = {
  ['case sensitive'] = { args = { 'hello/world', 'World' }, want = false },
  ['empty suffix'] = { args = { 'hello', '' }, want = true },
  equal = { args = { 'hello', 'hello' }, want = true },
  ['longer suffix'] = { args = { 'lo', 'hello' }, want = false },
  mismatch = { args = { 'hello/world', 'hello' }, want = false },
  suffix = { args = { 'hello/world', 'world' }, want = true },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, endswith(unpack(case.args)))
  end
end
return tests
