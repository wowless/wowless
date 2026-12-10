local T, secureget = ...
return {
  ['array element'] = function()
    return T.match(1, 'bar', secureget({ 'foo', 'bar' }, 2))
  end,
  ['ignores __index function'] = function()
    local t = setmetatable({}, {
      __index = function()
        error('__index called')
      end,
    })
    return T.match(1, nil, secureget(t, 'moo'))
  end,
  ['ignores __index table'] = function()
    local t = setmetatable({}, { __index = { moo = 'cow' } })
    return T.match(1, nil, secureget(t, 'moo'))
  end,
  ['is a C function'] = function()
    return T.match(1, false, (pcall(coroutine.create, secureget)))
  end,
  ['missing key'] = function()
    return T.match(1, nil, secureget({}, 'moo'))
  end,
  ['nil key'] = function()
    return T.match(1, nil, secureget({}, nil))
  end,
  ['non-table'] = function()
    local msg = 'bad argument #1 to \'?\' (Usage: local value = secureget(table [, key]))'
    return T.match(2, false, msg, pcall(secureget, 42, 'moo'))
  end,
  ['present key'] = function()
    return T.match(1, 'cow', secureget({ moo = 'cow' }, 'moo'))
  end,
}
