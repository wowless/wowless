local _, G = ...

-- Tests of facilities FrameXML puts in the environment. Lite mode loads no
-- FrameXML, so none of this applies there.
if _G.__wowless and _G.__wowless.lite then
  return
end

local assertEquals = G.assertEquals

G.testsuite.framexml = function()
  return {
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
