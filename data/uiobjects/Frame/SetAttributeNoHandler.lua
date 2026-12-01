-- Stores the value untainted, as SetAttribute.lua does.
return function(self, name, value)
  if type(value) == 'string' then
    debug.setobjecttaint(value, nil)
  end
  self.attributes[name] = (debug.setvaluetaint(value, nil))
end
