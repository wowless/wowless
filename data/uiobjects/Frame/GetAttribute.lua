return function(self, arg1, arg2, ...)
  local attrs = self.attributes
  if arg1 and not arg2 then
    local slot = attrs[arg1]
    return slot and slot.value
  elseif not arg2 or select('#', ...) == 0 then
    local taint = _G.THETAINT and '\nLua Taint: ' .. _G.THETAINT or ''
    error('Arguments: ("name")' .. taint, 0)
  else
    arg1 = arg1 or ''
    local arg3 = (...) or ''
    local keys = {
      arg1 .. arg2 .. arg3,
      '*' .. arg2 .. arg3,
      arg1 .. arg2 .. '*',
      '*' .. arg2 .. '*',
      arg2,
    }
    for _, k in ipairs(keys) do
      local slot = attrs[k]
      if slot and slot.value ~= nil then
        return slot.value
      end
    end
    return nil
  end
end
