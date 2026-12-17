local security = ...
local function finish(ok, ...)
  if not ok then
    error((...), 0)
  end
  return true, ...
end
-- The function runs with the taint of its last tainted argument, even one it
-- doesn't read, or else with the taint the attribute was set with. That can be
-- secure: the caller's own taint never matters.
local function getTaint(slot, ...)
  for i = select('#', ...), 1, -1 do
    local taint = debug.getvaluetaint((select(i, ...)))
    if taint then
      return taint
    end
  end
  return slot.taint
end
return function(self, name, ...)
  local slot = self.attributes[name]
  if not slot or type(slot.value) ~= 'function' then
    return false
  end
  return finish(security.CallSandboxAs(getTaint(slot, ...), slot.value, ...))
end
