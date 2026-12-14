local T, geterrorhandler, securecallmethod, seterrorhandler = ...

local function callWithHandler(...)
  local oldhandler = geterrorhandler()
  local err
  seterrorhandler(function(e)
    err = e
  end)
  local results = { pcall(securecallmethod, ...) }
  seterrorhandler(oldhandler)
  T.assertEquals(true, results[1])
  return err, unpack(results, 2)
end

return {
  ['calls the method'] = function()
    local obj = {
      value = 5,
      add = function(self, amount)
        return self.value + amount, 'done'
      end,
    }
    return T.match(3, nil, 8, 'done', callWithHandler(obj, 'add', 3))
  end,
  ['error in method'] = function()
    local obj = {
      run = function()
        error('oops', 0)
      end,
    }
    return T.match(1, 'oops', callWithHandler(obj, 'run'))
  end,
  ['ignores __index'] = function()
    local obj = setmetatable({}, {
      __index = {
        run = function()
          return true
        end,
      },
    })
    return T.match(1, 'attempt to call a nil value', callWithHandler(obj, 'run'))
  end,
  ['missing method'] = function()
    return T.match(1, 'attempt to call a nil value', callWithHandler({}, 'run'))
  end,
  ['no results'] = function()
    return T.match(1, nil, callWithHandler({ run = function() end }, 'run'))
  end,
}
