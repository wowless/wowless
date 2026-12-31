local scripts = ...
return function(self, name, value)
  name = debug.setvaluetaint(name, nil)
  value = debug.setvaluetaint(value, nil)
  self.attributes[name] = { taint = _G.THETAINT, value = value }
  scripts.RunScript(self, 'OnAttributeChanged', name, value)
end
