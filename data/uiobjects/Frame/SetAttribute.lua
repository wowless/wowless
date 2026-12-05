local scripts = ...
-- The client keeps attributes outside Lua, so a stored value carries no taint (it is how addons
-- configure secure buttons). Strings are objects with their own taint here, so clear that too.
local function Untainted(value)
  if type(value) == 'string' then
    debug.setobjecttaint(value, nil)
  end
  return (debug.setvaluetaint(value, nil))
end
return function(self, name, value)
  value = Untainted(value)
  self.attributes[name] = value
  scripts.RunScript(self, 'OnAttributeChanged', name, value)
end
