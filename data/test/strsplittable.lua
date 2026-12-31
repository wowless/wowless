local T, strsplittable = ...

return {
  ['no stack limit'] = function()
    return T.match(1, 10000, #strsplittable(' ', (' '):rep(9999)))
  end,
}
