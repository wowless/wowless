return function(self, mask)
  for i, m in ipairs(self.maskTextures) do
    if m == mask then
      table.remove(self.maskTextures, i)
      return
    end
  end
end
