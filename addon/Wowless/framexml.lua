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
      -- Three taints tell apart whose the function runs with: the attribute's
      -- name has ours, its value has WowlessTaintedValue's, and the code that
      -- sets it has loadstring's. The function is FrameXML's own, and stores a
      -- new table in ON_BAR_HIGHLIGHT_MARKS.
      local loadstringTaint = '*** ForceTaint_Strong ***'
      local attribute = 'UIPanelLayout-showFailedFunc'
      -- Created before loadstring taints this function, so it has our taint.
      local function execute(f)
        f:ExecuteAttribute(attribute)
        return { _G.issecurevalue({}) }
      end
      local set = assert(loadstring([[
        local f, method, name, value = ...
        f[method](f, name, value)
        return { issecurevalue({}) }, { issecurevalue(name) }, { issecurevalue(value) }
      ]]))
      local tests = {}
      for _, method in ipairs({ 'SetAttribute', 'SetAttributeNoHandler' }) do
        tests[method] = function()
          -- ShowUIPanel hands over to FrameXML's panel manager by setting an
          -- attribute, whose handler runs secure. While blocker is open the
          -- manager refuses to show any other panel, and calls the refused
          -- panel's showFailedFunc with ExecuteAttribute.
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
          local caller, name, value = set(refused, method, attribute, _G.WowlessTaintedValue)
          local before = _G.ON_BAR_HIGHLIGHT_MARKS
          _G.ShowUIPanel(blocker, nil, 'wowless')
          _G.ShowUIPanel(refused)
          local after = _G.ON_BAR_HIGHLIGHT_MARKS
          local taint = { _G.issecurevariable('ON_BAR_HIGHLIGHT_MARKS') }
          local blockerShown, refusedShown = blocker:IsShown(), refused:IsShown()
          _G.HideUIPanel(blocker)
          return {
            blockerShown = function()
              assertEquals(true, blockerShown)
            end,
            called = function()
              assertEquals(false, before == after)
            end,
            callerTaint = function()
              check2(false, loadstringTaint, unpack(caller, 1, 2))
            end,
            contextKey = function()
              assertEquals('wowless', blocker.uiPanelContextKey)
            end,
            managerIsSecure = function()
              check2(true, nil, _G.issecurevariable(blocker, 'uiPanelContextKey'))
            end,
            nameTaint = function()
              check2(false, addonName, unpack(name, 1, 2))
            end,
            refusedShown = function()
              assertEquals(false, refusedShown)
            end,
            taint = function()
              check2(false, loadstringTaint, unpack(taint, 1, 2))
            end,
            valueTaint = function()
              check2(false, 'WowlessTaintedValue', unpack(value, 1, 2))
            end,
          }
        end
      end
      -- Here the code calling ExecuteAttribute is itself tainted, by us. The
      -- function still runs with the taint of the code that set the attribute.
      tests.taintedCaller = function()
        local f = CreateFrame('Frame')
        set(f, 'SetAttribute', attribute, _G.WowlessTaintedValue)
        local before = _G.ON_BAR_HIGHLIGHT_MARKS
        local caller = execute(f)
        local after = _G.ON_BAR_HIGHLIGHT_MARKS
        local taint = { _G.issecurevariable('ON_BAR_HIGHLIGHT_MARKS') }
        return {
          called = function()
            assertEquals(false, before == after)
          end,
          callerTaint = function()
            check2(false, addonName, unpack(caller, 1, 2))
          end,
          taint = function()
            check2(false, loadstringTaint, unpack(taint, 1, 2))
          end,
        }
      end
      return tests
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
    ['hooksecurefunc taint'] = function()
      -- The original and the hook each run with the taint of their function
      -- value if it has one, or else with their last argument's, whoever
      -- stores the original, installs the hook or calls. Our functions are
      -- created first: loadstring taints the function that calls it.
      local ours = {
        call = function(t, ...)
          t.f(...)
        end,
        contains = function(tbl, t)
          local result = _G.ContainsIf(tbl, t.f)
          return result
        end,
        fetchGetTime = function(t)
          t.f = _G.GetTime
        end,
        getFrameLevel = function(f, ...)
          local level = f:GetFrameLevel(...)
          return level
        end,
        hook = function(t, key, fn)
          _G.hooksecurefunc(t, key, fn)
        end,
        new = function()
          return {}
        end,
        nothing = function() end,
        store = function(t, fn)
          t.f = fn
        end,
      }
      local theirs = assert(loadstring([[
        return {
          call = function(t, ...)
            t.f(...)
          end,
          contains = function(tbl, t)
            local result = ContainsIf(tbl, t.f)
            return result
          end,
          fetchGetTime = function(t)
            t.f = GetTime
          end,
          getFrameLevel = function(f, ...)
            local level = f:GetFrameLevel(...)
            return level
          end,
          hook = function(t, key, fn)
            hooksecurefunc(t, key, fn)
          end,
          new = function()
            return {}
          end,
          nothing = function() end,
          store = function(t, fn)
            t.f = fn
          end,
        }
      ]]))()
      local sides = { loadstring = theirs, ours = ours }
      local taints = { loadstring = '*** ForceTaint_Strong ***', ours = addonName }
      local data, loadstringValue = _G.WowlessData.Build, theirs.new()
      local arglists = {
        -- The frame a method is called on is also an argument, with our taint.
        ['none'] = { args = {}, taint = addonName },
        ['data'] = { args = { data }, taint = 'WowlessData' },
        ['data, loadstring'] = { args = { data, loadstringValue }, taint = '*** ForceTaint_Strong ***' },
        ['loadstring, data'] = { args = { loadstringValue, data }, taint = 'WowlessData' },
      }
      -- FrameXML's own function, in a value with WowlessTaintedValue's taint.
      -- It ignores its arguments and stores a new table in
      -- ON_BAR_HIGHLIGHT_MARKS.
      local tainted = _G.WowlessTaintedValue
      local tests = {}
      local function addTainted(name, caller, t, args)
        tests[name] = function()
          local before = _G.ON_BAR_HIGHLIGHT_MARKS
          caller.call(t, unpack(args))
          local after = _G.ON_BAR_HIGHLIGHT_MARKS
          local taint = { _G.issecurevariable('ON_BAR_HIGHLIGHT_MARKS') }
          return {
            called = function()
              assertEquals(false, before == after)
            end,
            taint = function()
              check2(false, 'WowlessTaintedValue', unpack(taint, 1, 2))
            end,
          }
        end
      end
      for ik, installer in pairs(sides) do
        for ck, caller in pairs(sides) do
          for sk, storer in pairs(sides) do
            -- ContainsIf is secure. It returns a new boolean, with the taint
            -- that calling the original with data leaves it with.
            tests[('secure caller of original stored by %s, hooked by %s, from %s'):format(sk, ik, ck)] = function()
              local t = {}
              storer.fetchGetTime(t)
              installer.hook(t, 'f', installer.nothing)
              check2(false, taints[sk], _G.issecurevalue(caller.contains({ data }, t)))
            end
          end
          for ak, arglist in pairs(arglists) do
            local suffix = (', hooked by %s, called by %s, args (%s)'):format(ik, ck, ak)
            tests['clean original' .. suffix] = function()
              -- A frame's own method is clean.
              local f = CreateFrame('Frame')
              installer.hook(f, 'GetFrameLevel', installer.nothing)
              check2(false, arglist.taint, _G.issecurevalue(caller.getFrameLevel(f, unpack(arglist.args))))
            end
            for sk, storer in pairs(sides) do
              local original, hooked = {}, {}
              storer.store(original, tainted)
              installer.hook(original, 'f', installer.nothing)
              addTainted('tainted original stored by ' .. sk .. suffix, caller, original, arglist.args)
              storer.store(hooked, storer.nothing)
              installer.hook(hooked, 'f', tainted)
              addTainted('tainted hook, original stored by ' .. sk .. suffix, caller, hooked, arglist.args)
            end
          end
        end
      end
      if not _G.__wowless then -- issue #929
        -- SetAttribute passes its value to the handler without the value's
        -- taint. The handler, our hooksecurefunc value, runs with our taint.
        tests['clean hook installed by us'] = function()
          local f = CreateFrame('Frame')
          theirs.fetchGetTime(f)
          f:SetScript('OnAttributeChanged', _G.hooksecurefunc)
          f:SetAttribute('f', tainted)
          local before = _G.ON_BAR_HIGHLIGHT_MARKS
          theirs.call(f, data)
          local after = _G.ON_BAR_HIGHLIGHT_MARKS
          local taint = { _G.issecurevariable('ON_BAR_HIGHLIGHT_MARKS') }
          return {
            called = function()
              assertEquals(false, before == after)
            end,
            taint = function()
              check2(false, addonName, unpack(taint, 1, 2))
            end,
          }
        end
      end
      return tests
    end,
    ['secure code takes the last taint it reads'] = function()
      -- ContainsIf(tbl, pred) returns a new boolean after calling pred on
      -- tbl's values, and AccumulateOp(tbl, op) a new number. Both are
      -- FrameXML's own, so their results have the taint they end up with. Our
      -- functions are created first: loadstring taints the function that calls
      -- it.
      local ours = {
        accumulate = function(tbl, op)
          local result = _G.AccumulateOp(tbl, op)
          return result
        end,
        contains = function(tbl, pred)
          local result = _G.ContainsIf(tbl, pred)
          return result
        end,
        new = function(value)
          return { value }
        end,
        nothing = function() end,
        one = function()
          return 1
        end,
      }
      local theirs = assert(loadstring([[
        return {
          accumulate = function(tbl, op)
            local result = AccumulateOp(tbl, op)
            return result
          end,
          contains = function(tbl, pred)
            local result = ContainsIf(tbl, pred)
            return result
          end,
          new = function(value)
            return { value }
          end,
          nothing = function() end,
          one = function()
            return 1
          end,
        }
      ]]))()
      local sides = { loadstring = theirs, ours = ours }
      local taints = { loadstring = '*** ForceTaint_Strong ***', ours = addonName }
      local data = _G.WowlessData.Build
      local function returnsData()
        return data
      end
      local tests = {
        dataTaint = function()
          check2(false, 'WowlessData', _G.issecurevalue(data))
        end,
      }
      local function add(name, taint, value)
        tests[name] = function()
          check2(false, taint, _G.issecurevalue(value))
        end
      end
      for ck, caller in pairs(sides) do
        for tk, maker in pairs(sides) do
          local tbl = maker.new(data)
          local prefix = ('called by %s, table by %s, '):format(ck, tk)
          add(prefix .. 'callback returns data', 'WowlessData', caller.contains(tbl, returnsData))
          add(prefix .. 'empty', taints[tk], caller.contains(maker.new(), ours.nothing))
          for bk, callback in pairs(sides) do
            local name = prefix .. 'callback by ' .. bk
            add(name .. ' returns nothing', taints[tk], caller.contains(tbl, callback.nothing))
            add(name .. ' returns number', taints[bk], caller.accumulate(tbl, callback.one))
            add(name .. ' returns true', taints[bk], caller.contains(tbl, callback.one))
          end
        end
      end
      return tests
    end,
  }
end
