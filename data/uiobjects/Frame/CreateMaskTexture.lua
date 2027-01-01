local api, templates = ...
return function(self, name, layer, inherits, sublevel)
  if inherits and not templates.GetTemplateInfo(inherits) then
    local taint = _G.THETAINT and '\nLua Taint: ' .. _G.THETAINT or ''
    local prefix = self.name or self:GetObjectType()
    error(('%s:CreateMaskTexture(): Couldn\'t find inherited node "%s"%s'):format(prefix, inherits, taint), 0)
  end
  return api.CreateChildUIObject('masktexture', self, name, inherits, layer, sublevel)
end
