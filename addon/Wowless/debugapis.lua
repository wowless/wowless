local _, G = ...

local assertEquals = G.assertEquals

G.testsuite.debugapis = function()
  if _G.__wowless then -- TODO not implemented
    return
  end
  local function height()
    local h = _G.GetCallstackHeight()
    return h
  end
  return {
    GetCallstackHeight = function()
      local base = height()
      local nested = (function()
        local h = height()
        return h
      end)()
      local _, viapcall = pcall(height)
      local viascript
      local f = CreateFrame('Frame')
      f:Hide()
      f:SetScript('OnShow', function()
        viascript = height()
      end)
      f:Show()
      -- Each Lua function counts, and so does each C function.
      return G.assertRecursivelyEqual({ base + 1, base + 1, base + 2 }, { nested, viapcall, viascript })
    end,
    GetSourceLocation = function()
      local function callee()
        local loc, stack = _G.GetSourceLocation(), _G.debugstack(1, 1, 0)
        return loc, stack
      end
      local callerstack, loc, calleestack = _G.debugstack(1, 1, 0), callee()
      -- With the flag, GetSourceLocation reports where the function calling it was called.
      local stack = _G.WowlessData.Config.addon.getsourcelocationcaller and callerstack or calleestack
      assertEquals('@Interface/AddOns/Wowless/debugapis.lua:' .. stack:match(':(%d+):'), loc)
    end,
    ['Region:GetSourceLocation from CreateFrame'] = function()
      return G.check1('UnknownFile:0', CreateFrame('Frame'):GetSourceLocation())
    end,
  }
end
