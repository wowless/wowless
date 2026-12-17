local addonName, G = ...

-- Tests of facilities FrameXML puts in the environment. Lite mode loads no
-- FrameXML, so none of this applies there.
if _G.__wowless and _G.__wowless.lite then
  return
end

local assertEquals, check2 = G.assertEquals, G.check2

G.testsuite.framexml = function()
  return {
    ExecuteAttribute = function()
      if _G.__wowless then -- issue #937
        return
      end
      -- ShowUIPanel hands over to FrameXML's panel manager by setting an
      -- attribute, whose handler runs secure. While blocker is open the
      -- manager refuses to show any other panel, and calls the refused
      -- panel's showFailedFunc with ExecuteAttribute. The function here is
      -- FrameXML's own, so only the attribute value carries this addon's taint.
      -- It stores a new table in ON_BAR_HIGHLIGHT_MARKS.
      local blocker = CreateFrame('Frame')
      blocker:Hide()
      blocker:SetAttribute('UIPanelLayout-allowOtherPanels', 1)
      blocker:SetAttribute('UIPanelLayout-area', 'center')
      blocker:SetAttribute('UIPanelLayout-defined', true)
      blocker:SetAttribute('UIPanelLayout-neverAllowOtherPanels', 1)
      blocker:SetAttribute('UIPanelLayout-whileDead', 1)
      local refused = CreateFrame('Frame')
      refused:Hide()
      refused:SetAttribute('UIPanelLayout-area', 'center')
      refused:SetAttribute('UIPanelLayout-defined', true)
      refused:SetAttribute('UIPanelLayout-showFailedFunc', _G.ClearOnBarHighlightMarks)
      local before = _G.ON_BAR_HIGHLIGHT_MARKS
      _G.ShowUIPanel(blocker, nil, 'wowless')
      _G.ShowUIPanel(refused)
      local blockerShown, refusedShown = blocker:IsShown(), refused:IsShown()
      _G.HideUIPanel(blocker)
      return {
        blockerShown = function()
          assertEquals(true, blockerShown)
        end,
        called = function()
          assertEquals(false, before == _G.ON_BAR_HIGHLIGHT_MARKS)
        end,
        contextKey = function()
          assertEquals('wowless', blocker.uiPanelContextKey)
        end,
        managerIsSecure = function()
          check2(true, nil, _G.issecurevariable(blocker, 'uiPanelContextKey'))
        end,
        refusedShown = function()
          assertEquals(false, refusedShown)
        end,
        taint = function()
          check2(false, addonName, _G.issecurevariable('ON_BAR_HIGHLIGHT_MARKS'))
        end,
      }
    end,
    SecureHandlerSetFrameRef = function()
      local header = CreateFrame('Frame')
      local ref = CreateFrame('Frame')
      _G.SecureHandlerSetFrameRef(header, 'ref', ref)
      local handle = header:GetAttribute('frameref-ref') -- issue #932
      return {
        identity = function()
          assertEquals(false, handle == ref)
        end,
        metatable = function()
          assertEquals(false, getmetatable(handle))
        end,
        roundtrip = function()
          assertEquals(ref, _G.GetFrameHandleFrame(handle))
        end,
        tostring = function()
          assertEquals('userdata: ', tostring(handle):sub(1, 10))
        end,
        type = function()
          assertEquals('userdata', type(handle))
        end,
      }
    end,
  }
end
