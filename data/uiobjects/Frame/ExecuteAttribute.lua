local security = ...
local function finish(ok, ...)
  if not ok then
    error((...), 0)
  end
  return true, ...
end
return function(self, name, ...)
  local slot = self.attributes[name]
  if not slot or type(slot.value) ~= 'function' then
    return false
  end
  -- The taint the attribute was set with wins over the caller's own.
  return finish(security.CallSandboxAs(slot.taint or _G.THETAINT, slot.value, ...))
end
