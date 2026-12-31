return function(self, value)
  self.checked = not not value
  if self.checkedTexture then
    self.checkedTexture:SetShown(self.checked)
  end
  if self.disabledCheckedTexture then
    self.disabledCheckedTexture:SetShown(self.checked and self.buttonState == 'DISABLED')
  end
end
