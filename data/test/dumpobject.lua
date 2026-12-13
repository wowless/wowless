local T, dumpobject = ...
local function dumper(...)
  local results = { n = select('#', ...), ... }
  return setmetatable({}, {
    __dump = function()
      return unpack(results, 1, results.n)
    end,
  })
end
return {
  ['first __dump result'] = function()
    return T.match(1, 'first', dumpobject(dumper('first', 'second')))
  end,
  ['no __dump'] = function()
    return T.match(1, nil, dumpobject({}))
  end,
  ['no args'] = function()
    return T.match(1, nil, dumpobject())
  end,
  ['no __dump results'] = function()
    return T.match(1, nil, dumpobject(dumper()))
  end,
  ['passes the object'] = function()
    local arg
    local obj = setmetatable({}, {
      __dump = function(...)
        arg = { n = select('#', ...), ... }
      end,
    })
    dumpobject(obj)
    return T.match(2, 1, obj, arg.n, arg[1])
  end,
  string = function()
    return T.match(1, nil, dumpobject('value'))
  end,
  ['__dump result'] = function()
    return T.match(1, 'dumped', dumpobject(dumper('dumped')))
  end,
}
