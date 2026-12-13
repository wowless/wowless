local T, mapvalues = ...
local function double(v)
  return v * 2
end
return {
  ['first result only'] = function()
    return T.match(
      2,
      'a1',
      'a2',
      mapvalues(function(v)
        return 'a' .. v, 'extra'
      end, 1, 2)
    )
  end,
  ['maps each value'] = function()
    return T.match(3, 2, 4, 6, mapvalues(double, 1, 2, 3))
  end,
  ['nil values'] = function()
    return T.match(
      2,
      true,
      false,
      mapvalues(function(v)
        return v == nil
      end, nil, 1)
    )
  end,
  ['no args errors'] = function()
    return T.match(2, false, 'bad argument #1 to \'?\' (function expected, got no value)', pcall(mapvalues))
  end,
  ['no values'] = function()
    T.check0(mapvalues(double))
  end,
  ['non-function errors'] = function()
    return T.match(2, false, 'bad argument #1 to \'?\' (function expected, got number)', pcall(mapvalues, 1, 2))
  end,
  ['passes only the value'] = function()
    return T.match(
      2,
      1,
      1,
      mapvalues(function(...)
        return select('#', ...)
      end, 'a', 'b')
    )
  end,
}
