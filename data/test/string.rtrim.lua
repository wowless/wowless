local T, rtrim = ...
local cases = {
  ['all trimmed'] = { args = { '   ' }, want = '' },
  ['custom characters'] = { args = { '--value--', '-' }, want = '--value' },
  default = { args = { ' \t\r\nvalue \t\r\n' }, want = ' \t\r\nvalue' },
  empty = { args = { '' }, want = '' },
  ['nothing to trim'] = { args = { 'value', 'x' }, want = 'value' },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, rtrim(unpack(case.args)))
  end
end
return tests
