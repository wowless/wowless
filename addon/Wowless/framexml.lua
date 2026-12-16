local _, G = ...

-- Tests of facilities FrameXML puts in the environment. Lite mode loads no
-- FrameXML, so none of this applies there.
if _G.__wowless and _G.__wowless.lite then
  return
end

local assertEquals = G.assertEquals

G.testsuite.framexml = function()
  return {
    -- FrameXML binds the minimap zone text button's OnEvent, which stores a
    -- computed string in self.tooltipText whatever the event, so the
    -- field's taint is the taint the handler ran with. The addon dispatches
    -- it by registering ADDON_LOADED and loading an addon, hooks it, gets
    -- the hooked handler and calls it itself. The handler runs with the
    -- taint of whatever calls it, a dispatch secure; a hook always runs with
    -- the taint of the code that hooked it. -- issue #929
    hookedScriptTaint = function()
      -- Classic Era's zone text button has no OnEvent.
      if not _G.MinimapZoneTextButtonMixin then
        return
      end
      local f = _G.MinimapZoneTextButton or _G.MinimapCluster.ZoneTextButton
      local key = 'tooltipText'
      local function written()
        return { _G.issecurevariable(f, key) }
      end
      local function dispatch(addon)
        local wasLoaded = _G.C_AddOns.IsAddOnLoaded(addon)
        rawset(f, key, nil)
        f:RegisterEvent('ADDON_LOADED')
        _G.C_AddOns.LoadAddOn(addon)
        f:UnregisterEvent('ADDON_LOADED')
        return { wasLoaded = wasLoaded, written = written() }
      end
      local function call(fn)
        rawset(f, key, nil)
        fn(f)
        return written()
      end
      local orig = f:GetScript('OnEvent')
      local beforeHook = dispatch('Blizzard_DebugTools')
      local hookRuns = {}
      f:HookScript('OnEvent', function(self)
        table.insert(hookRuns, { secure = _G.issecure(), sawOriginal = rawget(self, key) ~= nil })
      end)
      local hooked = f:GetScript('OnEvent')
      local afterHook = dispatch('Blizzard_MacroUI')
      local direct = call(hooked)
      local origDirect = call(orig)
      -- WowlessHookTaint, as it loads, hooks OnEvent again with the secure
      -- MinimapZoneTextButtonMixin.OnEvent; its ADDON_LOADED then dispatches
      -- the handler. Its hook runs last, so tooltipText shows its taint.
      local foreignDispatch = dispatch('WowlessHookTaint')
      local foreignDirect = call(f:GetScript('OnEvent'))
      return {
        afterHookDispatch = function()
          return G.assertRecursivelyEqual({ wasLoaded = false, written = { true } }, afterHook)
        end,
        beforeHookDispatch = function()
          return G.assertRecursivelyEqual({ wasLoaded = false, written = { true } }, beforeHook)
        end,
        directCall = function()
          return G.assertRecursivelyEqual({ false, 'Wowless' }, direct)
        end,
        foreignHookDirectCall = function()
          return G.assertRecursivelyEqual({ false, 'WowlessHookTaint' }, foreignDirect)
        end,
        foreignHookDispatch = function()
          return G.assertRecursivelyEqual(
            { wasLoaded = false, written = { false, 'WowlessHookTaint' } },
            foreignDispatch
          )
        end,
        hookRuns = function()
          -- Dispatch, the direct call, the foreign hook's dispatch and its
          -- direct call.
          return G.assertRecursivelyEqual({
            { secure = false, sawOriginal = true },
            { secure = false, sawOriginal = true },
            { secure = false, sawOriginal = true },
            { secure = false, sawOriginal = true },
          }, hookRuns)
        end,
        hookedIsCFunction = function()
          assertEquals(false, pcall(coroutine.create, hooked))
        end,
        hookedIsNew = function()
          assertEquals(false, hooked == orig)
        end,
        origDirectCall = function()
          return G.assertRecursivelyEqual({ false, 'Wowless' }, origDirect)
        end,
        origIsMixinMethod = function()
          assertEquals(_G.MinimapZoneTextButtonMixin.OnEvent, orig)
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
