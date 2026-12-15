local scripts = ...
-- Attributes discard the caller's taint. So does the name handed to
-- OnAttributeChanged: FrameXML's secure handler API reads it before it makes
-- a frame handle, which it only does while secure.
return function(self, name, value)
  name = debug.setvaluetaint(name, nil)
  value = debug.setvaluetaint(value, nil)
  self.attributes[name] = value
  scripts.RunScript(self, 'OnAttributeChanged', name, value)
end
