local T, freeze, isfrozen = ...
return {
  ['not frozen'] = function()
    return T.match(1, false, isfrozen({}))
  end,
  ['preserves reads'] = function()
    local t = freeze({ 'alpha', named = 'beta' })
    return T.match(3, 'alpha', 'beta', 1, t[1], t.named, #t)
  end,
  ['refreeze'] = function()
    local t = {}
    freeze(t)
    return {
      freeze = function()
        return T.match(1, t, freeze(t))
      end,
      isfrozen = function()
        return T.match(1, true, isfrozen(t))
      end,
    }
  end,
  ['rejects new keys'] = function()
    local t = freeze({})
    T.check2(
      false,
      'data/test/table.freeze.lua:28: attempted to perform indexed assignment on a frozen table',
      pcall(function()
        t.key = 'value'
      end)
    )
    return T.match(1, nil, t.key)
  end,
  ['rejects overwrites'] = function()
    local t = freeze({ key = 'value' })
    T.check2(
      false,
      'data/test/table.freeze.lua:39: attempted to perform indexed assignment on a frozen table',
      pcall(function()
        t.key = 'changed'
      end)
    )
    return T.match(1, 'value', t.key)
  end,
  ['rejects rawset'] = function()
    local t = freeze({})
    T.check2(false, 'attempted to perform indexed assignment on a frozen table', pcall(rawset, t, 'key', 'value'))
    return T.match(1, nil, t.key)
  end,
  ['rejects setmetatable'] = function()
    return T.match(2, false, 'attempted to replace metatable of a frozen table', pcall(setmetatable, freeze({}), {}))
  end,
  ['returns the table'] = function()
    local t = {}
    return T.match(1, t, freeze(t))
  end,
  ['sets frozen'] = function()
    local t = {}
    freeze(t)
    return T.match(1, true, isfrozen(t))
  end,
}
