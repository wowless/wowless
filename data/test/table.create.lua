local T, create = ...
local cases = {
  ['array hint'] = { args = { 3 } },
  ['both hints'] = { args = { 3, 2 } },
  ['zero hints'] = { args = { 0, 0 } },
}
local tests = {
  ['new table each call'] = function()
    T.assertEquals(false, create(0) == create(0))
  end,
}
for name, case in pairs(cases) do
  tests[name] = function()
    local t = T.retn(1, create(unpack(case.args)))
    return T.match(2, 'table', nil, type(t), (next(t)))
  end
end
return tests
