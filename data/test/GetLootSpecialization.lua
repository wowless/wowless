local T, GetLootSpecialization = ...
return {
  default = function()
    return T.match(1, 0, GetLootSpecialization())
  end,
}
