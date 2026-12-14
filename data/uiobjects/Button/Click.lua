local scripts = ...
return function(self, button, down)
  if self.beingClicked then
    return
  end
  if self:IsObjectType('CheckButton') then
    self:SetChecked(not self:GetChecked())
  end
  if self:IsEnabled() then
    self.beingClicked = true
    scripts.RunScript(self, 'PreClick', button, down)
    scripts.RunScript(self, 'OnClick', button, down)
    scripts.RunScript(self, 'PostClick', button, down)
    self.beingClicked = false
  end
end
