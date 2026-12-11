-- Attributes discard the caller's taint.
return function(self, name, value)
  self.attributes[name] = debug.setvaluetaint(value, nil)
end
