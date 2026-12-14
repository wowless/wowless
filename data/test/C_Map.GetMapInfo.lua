local T, GetMapInfo = ...
return {
  nonsense = function()
    return T.match(0, GetMapInfo(999999))
  end,
}
