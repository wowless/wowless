-- Frame attributes discard the caller's taint: secure code can read what
-- tainted code stored. Signed code is needed to observe that.

local case = _G.case

case('CreateFrame: SetAttribute discards the value\'s taint', function()
  local f = _G.CreateFrame('Frame')
  securecall(function()
    forceinsecure()
    f:SetAttribute('wowless', 'value')
  end)
  assert(issecure(), 'expected securecall to leave the case secure')
  assert(f:GetAttribute('wowless') == 'value')
  assert(issecure(), 'expected reading the attribute to leave the case secure')
end)

case('CreateFrame: SetAttributeNoHandler discards the value\'s taint', function()
  local f = _G.CreateFrame('Frame')
  securecall(function()
    forceinsecure()
    f:SetAttributeNoHandler('wowless', 'value')
  end)
  assert(issecure(), 'expected securecall to leave the case secure')
  assert(f:GetAttribute('wowless') == 'value')
  assert(issecure(), 'expected reading the attribute to leave the case secure')
end)

-- FrameXML's secure handler API (SecureHandlerSetFrameRef and friends) works
-- through OnAttributeChanged on a secure frame. Its handler matches the name
-- before it makes a frame handle, which it only does while secure.
case('CreateFrame: SetAttribute hands OnAttributeChanged a secure name', function()
  local f = _G.CreateFrame('Frame')
  local secure
  f:SetScript('OnAttributeChanged', function(_, name)
    if name:match('^wowless') then
      secure = issecure()
    end
  end)
  securecall(function()
    forceinsecure()
    f:SetAttribute('wowless', 'value')
  end)
  assert(secure, 'expected the handler to stay secure after reading the name')
end)
