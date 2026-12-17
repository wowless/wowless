local T, issecurevalue = ...
local taint = '*** ForceTaint_Strong ***'
return {
  ['copy of a secure value gets our taint'] = function()
    return T.match(2, false, taint, issecurevalue(string))
  end,
  ['copy of a tainted value keeps its taint'] = function()
    return T.match(2, false, T.addonName, issecurevalue(T.data))
  end,
  ['new value gets our taint'] = function()
    return T.match(2, false, taint, issecurevalue({}))
  end,
  ['passing a tainted value through a C function keeps our taint'] = function()
    if T.wowless then -- TODO keep a tainted stack's taint
      return
    end
    local _ = select(1, T.data)
    return T.match(2, false, taint, issecurevalue({}))
  end,
}
