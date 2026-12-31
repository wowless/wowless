local T, byte = ...

local str = ('x'):rep(8000)

return {
  ['stack limit'] = function()
    -- Arguments and results share the 8,000 stack slots a C function gets.
    -- Arguments after the third are ignored, but still take up slots.
    local cases = {
      ['3 arguments'] = {
        call = function(n)
          return byte(str, 1, n)
        end,
        most = 7997,
      },
      ['5 arguments'] = {
        call = function(n)
          return byte(str, 1, n, nil, nil)
        end,
        most = 7995,
      },
    }
    local function returns(case, n)
      return (pcall(function()
        T.assertEquals(n, select('#', case.call(n)))
      end))
    end
    local tests = {}
    for name, case in pairs(cases) do
      tests[name] = function()
        return {
          ['at the limit'] = function()
            return T.match(1, true, returns(case, case.most))
          end,
          ['over the limit'] = function()
            return T.match(1, false, returns(case, case.most + 1))
          end,
        }
      end
    end
    return tests
  end,
}
