local T, strsplit = ...

return {
  ['stack limit'] = function()
    local function str(n)
      return (' '):rep(n - 1)
    end
    local cases = {
      ['2 arguments'] = function(n)
        return ' ', str(n)
      end,
      ['5 arguments'] = function(n)
        return ' ', str(n), nil, nil, nil
      end,
      ['with a limit'] = function(n)
        return ' ', str(n + 1), n
      end,
    }
    local tests = {}
    for name, args in pairs(cases) do
      tests[name] = function()
        return {
          ['at the limit'] = function()
            return T.match(1, 4000, select('#', strsplit(args(4000))))
          end,
          ['over the limit'] = function()
            return T.match(2, false, 'strsplit(): Stack overflow', pcall(strsplit, args(4001)))
          end,
        }
      end
    end
    return tests
  end,
}
