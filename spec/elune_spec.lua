describe('lua environment', function()
  it('has elune symbols', function()
    assert.same('function', type(debug.gettime))
    assert.same('function', type(loadstring_untainted))
  end)
end)
describe('setfenv', function()
  local cases = {
    ['keeps the taint of a tainted function'] = {
      creator = 'creator',
      expected = 'creator',
    },
    ['taints an untainted function'] = {
      expected = 'setter',
    },
  }
  for name, case in pairs(cases) do
    it(name, function()
      local env = getfenv(1)
      local result = {
        pcall(function()
          debug.settaintmode('rw')
          -- The function's own taint, on an untainted reference.
          debug.setnewclosuretaint(case.creator)
          local f = function()
            return debug.getstacktaint()
          end
          debug.setnewclosuretaint(nil)
          debug.setstacktaint('setter')
          setfenv(f, env)
          debug.setstacktaint(nil)
          return f()
        end),
      }
      debug.settaintmode('disabled')
      debug.setstacktaint(nil)
      debug.setnewclosuretaint(nil)
      assert.same({ true, case.expected }, result)
    end)
  end
end)
