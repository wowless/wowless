local T, GetMapInfo_Vanilla = ...
return {
  nonsense = function()
    return T.match(0, GetMapInfo_Vanilla(999999))
  end,
}
