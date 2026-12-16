local T, issecurevariable, pcallwithenv = ...
return {
  taint = function()
    -- T.mixin was created by the harness, so it carries the harness's taint.
    -- pcallwithenv from this file, whose taint differs, leaves that taint as
    -- it is; T.mixin copies secure values with the taint it runs with.
    local t = {}
    T.check2(true, t, pcallwithenv(T.mixin, T.env, t, string))
    return T.match(2, false, T.addonName, issecurevariable(t, 'format'))
  end,
}
