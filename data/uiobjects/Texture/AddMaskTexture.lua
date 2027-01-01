return function(self, mask)
  local masks = self.maskTextures
  -- The client raises this even for a mask the texture already has.
  if #masks == 3 then
    local taint = _G.THETAINT and '\nLua Taint: ' .. _G.THETAINT or ''
    local name = self.name or self:GetObjectType()
    error(name .. ':AddMaskTexture(): Texture already has the maximum number of mask textures (3)' .. taint, 0)
  end
  for _, m in ipairs(masks) do
    if m == mask then
      return
    end
  end
  table.insert(masks, mask)
end
