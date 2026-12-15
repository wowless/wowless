local T, GetContainerNumSlots = ...
return {
  backpack = function()
    T.assertEquals(true, T.retn(1, GetContainerNumSlots(0)) > 0)
  end,
}
