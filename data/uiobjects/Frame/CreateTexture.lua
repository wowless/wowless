local api, xmleval = ...
return function(self, name, layer, inherits, sublevel)
  local texture = api.CreateChildUIObject('texture', self, name, inherits, layer, sublevel)
  xmleval.RaisePendingError((self.name or self:GetObjectType()) .. ':CreateTexture(): ')
  return texture
end
