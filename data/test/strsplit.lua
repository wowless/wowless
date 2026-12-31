local T, strsplit = ...

return {
  ['stack limit'] = function()
    local function str(n)
      return (' '):rep(n - 1)
    end
    return {
      ['at the limit'] = function()
        return T.match(1, 4000, select('#', strsplit(' ', str(4000))))
      end,
      ['over the limit'] = function()
        return T.match(2, false, 'strsplit(): Stack overflow', pcall(strsplit, ' ', str(4001)))
      end,
    }
  end,
}
