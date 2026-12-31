local T, settablesecurity = ...
local option = _G.Enum.TableSecurityOption.DisallowTaintedAccess
-- Tainted calls do nothing, not even check their arguments.
return {
  ['bad option'] = function()
    return T.match(0, settablesecurity({}, 99))
  end,
  ['no arguments'] = function()
    return T.match(0, settablesecurity())
  end,
  ['not a table'] = function()
    return T.match(0, settablesecurity(42, option))
  end,
  ['tainted code keeps access'] = function()
    local t = { key = 'value' }
    T.check0(settablesecurity(t, option))
    t.new = 'new'
    return T.match(2, 'value', 'new', t.key, t.new)
  end,
}
