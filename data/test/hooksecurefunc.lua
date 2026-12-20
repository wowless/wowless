local T, hooksecurefunc, issecurevariable, rawset = ...
return {
  ['direct call of a secure method with three taints'] = function()
    -- A control for the posthook cases: no hook. FrameXML provides
    -- MinimapZoneTextButtonMixin.OnEvent, which stores a computed tooltipText
    -- in its first argument. Separates the function value's taint from the
    -- calling code's: this file never touches the function value, and
    -- WowlessData.Build was stored by another addon.
    local source = T.env.MinimapZoneTextButtonMixin
    if not source then
      return
    end
    -- The harness reads OnEvent straight from the secure mixin.
    local holder = T.mixin({}, source)
    local _, fnTaint = issecurevariable(holder, 'OnEvent')
    local _, argTaint = issecurevariable(T.env.WowlessData, 'Build')
    local arg = T.env.WowlessData.Build
    holder.OnEvent(arg)
    local _, writeTaint = issecurevariable(arg, 'tooltipText')
    arg.tooltipText = nil
    local callerTaint = '*** ForceTaint_Strong ***'
    return {
      distinct = function()
        local ok = fnTaint ~= callerTaint and argTaint ~= callerTaint and fnTaint ~= argTaint
        T.assertEquals('distinct', ok and 'distinct' or tostring(fnTaint) .. ' / ' .. tostring(argTaint))
      end,
      taints = function()
        return T.assertRecursivelyEqual({
          arg = argTaint,
          fn = fnTaint,
          write = callerTaint,
        }, {
          arg = argTaint,
          fn = fnTaint,
          write = writeTaint,
        })
      end,
    }
  end,
  ['hooks members and returns original'] = function()
    local log = {}
    local func = function(a, b, c)
      table.insert(log, string.format('func(%d,%d,%d)', a, b, c))
      return a + 1, b + 1, c + 1
    end
    local hook = function(a, b, c)
      table.insert(log, string.format('hook(%d,%d,%d)', a, b, c))
      return a - 1, b - 1, c - 1
    end
    local t = { member = func }
    T.check0(hooksecurefunc(t, 'member', hook))
    assert(t.member ~= func)
    assert(t.member ~= hook)
    T.check3(13, 35, 57, t.member(12, 34, 56))
    T.assertEquals('func(12,34,56);hook(12,34,56)', table.concat(log, ';'))
  end,
  ['passes every argument to both'] = function()
    local args, hookargs
    local t = {
      declaresNone = function() end,
      variadic = function(...)
        args = { count = select('#', ...), values = { ... } }
      end,
    }
    local function hook(...)
      hookargs = { count = select('#', ...), values = { ... } }
    end
    hooksecurefunc(t, 'declaresNone', hook)
    hooksecurefunc(t, 'variadic', hook)
    local function call(name)
      args, hookargs = nil, nil
      t[name](1, nil, 'a', nil)
      return args, hookargs
    end
    local expected = { count = 4, values = { 1, nil, 'a' } }
    local _, declaresNoneHook = call('declaresNone')
    local variadic, variadicHook = call('variadic')
    return {
      declaresNoneHook = function()
        T.assertRecursivelyEqual(expected, declaresNoneHook)
      end,
      variadic = function()
        T.assertRecursivelyEqual(expected, variadic)
      end,
      variadicHook = function()
        T.assertRecursivelyEqual(expected, variadicHook)
      end,
    }
  end,
  ['posthook arguments keep their own taint'] = function()
    local t = {
      f = function() end,
    }
    -- rawset, installed with this file's taint, stores its third argument
    -- with whatever taint that argument has in the posthook. T.data was
    -- created by the harness, so it carries the harness's taint.
    hooksecurefunc(t, 'f', rawset)
    local _, vTaint = issecurevariable(T, 'data')
    local v = T.data
    local holder = { v = v }
    local arg = {}
    t.f(arg, 'k', v)
    return {
      argument = function()
        T.assertEquals(true, vTaint ~= '*** ForceTaint_Strong ***')
        return T.match(2, false, vTaint, issecurevariable(holder, 'v'))
      end,
      stored = function()
        return T.match(2, false, vTaint, issecurevariable(arg, 'k'))
      end,
    }
  end,
  ['secure posthook of a secure method keeps its installer taint'] = function()
    -- FrameXML provides both; MinimapZoneTextButtonMixin.OnEvent stores a
    -- computed tooltipText in its first argument.
    local pingable = T.env.PingableTypeMixin
    local source = T.env.MinimapZoneTextButtonMixin
    if not pingable or not source then
      return
    end
    -- A hook can't be removed, so hook a copy.
    local mixin = T.mixin({}, pingable)
    hooksecurefunc(mixin, 'UpdatePingAttributes', source.OnEvent)
    -- Reading a value with another taint must not change which taint the hook
    -- is called with.
    local _ = T.data
    local arg = {}
    mixin.UpdatePingAttributes(arg)
    return T.match(2, false, '*** ForceTaint_Strong ***', issecurevariable(arg, 'tooltipText'))
  end,
  ['unpacks nils'] = function()
    local func = function()
      return nil, 42, nil, nil
    end
    local hookWasCalled = false
    local hook = function()
      hookWasCalled = true
    end
    local env = { moocow = func }
    T.check0(hooksecurefunc(env, 'moocow', hook))
    T.check4(nil, 42, nil, nil, env.moocow())
    assert(hookWasCalled)
  end,
}
