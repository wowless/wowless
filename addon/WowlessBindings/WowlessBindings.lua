-- Called by the bodies in Bindings.xml.
_G.WowlessBindingsFired = {}
function _G.WowlessBindingsLog(what, keystate)
  table.insert(_G.WowlessBindingsFired, what .. ' ' .. tostring(keystate))
end
