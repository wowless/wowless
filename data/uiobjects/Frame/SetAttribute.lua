local scripts = ...
-- Attributes discard the caller's taint.
return function(self, name, value)
  value = debug.setvaluetaint(value, nil)
  self.attributes[name] = value
  scripts.RunScript(self, 'OnAttributeChanged', name, value)
end
