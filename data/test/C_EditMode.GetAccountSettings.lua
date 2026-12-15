local T, GetAccountSettings = ...
local numSettings = 0
for _ in pairs(T.env.Enum.EditModeAccountSetting) do
  numSettings = numSettings + 1
end
local settings = T.retn(1, GetAccountSettings())
local tests = {
  count = function()
    T.assertEquals(numSettings, #settings)
  end,
}
for i, s in ipairs(settings) do
  tests[tostring(i)] = function()
    T.assertEquals(i - 1, s.setting)
    T.assertEquals('number', type(s.value))
  end
end
return tests
