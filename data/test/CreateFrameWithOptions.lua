local T, CreateFrameWithOptions = ...
return {
  default = function()
    local frame = CreateFrameWithOptions({ frameType = 'Frame' })
    return {
      GetName = function()
        return T.match(1, nil, frame:GetName())
      end,
      GetObjectType = function()
        return T.match(1, 'Frame', frame:GetObjectType())
      end,
      GetParent = function()
        return T.match(1, nil, frame:GetParent())
      end,
      IsShown = function()
        return T.match(1, true, frame:IsShown())
      end,
    }
  end,
  hidden = function()
    local frame = CreateFrameWithOptions({ frameType = 'Frame', hidden = true })
    return T.match(1, false, frame:IsShown())
  end,
  id = function()
    local frame = CreateFrameWithOptions({ frameType = 'Frame', id = 42 })
    return T.match(1, 42, frame:GetID())
  end,
  name = function()
    local name = 'WowlessCreateFrameWithOptionsNameTest'
    local frame = CreateFrameWithOptions({ frameType = 'Frame', name = name })
    return {
      GetName = function()
        return T.match(1, name, frame:GetName())
      end,
      global = function()
        return T.match(1, frame, _G[name])
      end,
    }
  end,
  parent = function()
    local parent = CreateFrameWithOptions({ frameType = 'Frame' })
    local frame = CreateFrameWithOptions({ frameType = 'Frame', parent = parent })
    return T.match(1, parent, frame:GetParent())
  end,
}
