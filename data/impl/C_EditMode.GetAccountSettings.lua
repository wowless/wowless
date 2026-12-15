local datalua = ...
-- TODO the client's default values; for now every setting is 0.
return function()
  local t = {}
  for _, v in pairs(datalua.globals.Enum.EditModeAccountSetting) do
    t[v + 1] = { setting = v, value = 0 }
  end
  return t
end
