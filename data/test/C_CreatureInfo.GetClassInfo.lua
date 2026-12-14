local T, GetClassInfo = ...
return {
  nonsense = function()
    return T.match(1, nil, GetClassInfo(999999))
  end,
}
