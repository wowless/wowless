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
  -- The function runs with the taint of its last tainted argument, even one it
  -- doesn't read, or else with the taint the attribute was set with. That can
  -- be secure: the caller's own taint never matters.
  return finish(security.CallSandboxWithArgTaint(slot.taint, slot.value, ...))
end
