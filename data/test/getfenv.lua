local T, getfenv, issecurevariable, setfenv = ...
return {
  fnarg = function()
    return {
      set = function()
        local function f() end
        local t = {}
        T.check1(f, setfenv(f, t))
        T.check1(t, getfenv(f))
      end,
      unset = function()
        local function f() end
        T.check1(T.env, getfenv(f))
      end,
    }
  end,
  numarg = function()
    return {
      oneset = function()
        local function f()
          return getfenv(1)
        end
        local t = {}
        T.check1(f, setfenv(f, t))
        T.check1(t, f())
      end,
      oneunset = function()
        local function f()
          return getfenv(1)
        end
        T.check1(T.env, f())
      end,
      zero = function()
        T.check1(T.env, getfenv(0))
      end,
    }
  end,
  setfenvTaint = function()
    -- T.mixin was created by the harness, so it carries the harness's taint.
    -- setfenv from this file, whose taint differs, leaves that taint as it
    -- is; T.mixin then copies secure values with the taint it runs with.
    local mixin = T.mixin
    setfenv(mixin, getfenv(mixin))
    local t = mixin({}, string)
    return T.match(2, false, T.addonName, issecurevariable(t, 'format'))
  end,
  taint = function()
    -- getfenv returns the environment carrying the taint of the reference
    -- passed in, here the harness's; execution keeps this file's taint.
    local holder = {}
    holder.env = getfenv(T.match)
    holder.fresh = {}
    return {
      env = function()
        return T.match(2, false, T.addonName, issecurevariable(holder, 'env'))
      end,
      fresh = function()
        return T.match(2, false, '*** ForceTaint_Strong ***', issecurevariable(holder, 'fresh'))
      end,
    }
  end,
}
