local T, GetActiveConfigID, GetTraitTreeForSpec_Forever, GetConfigInfo_Forever = ...
return T.wowless and T.wowless.lite and {}
  or {
    activetree = function()
      local classID = select(3, _G.UnitClass('player'))
      local specID = _G.GetSpecializationInfoForClassID(classID, 1)
      local info = GetConfigInfo_Forever(GetActiveConfigID())
      T.assertEquals(1, #info.treeIDs)
      T.assertEquals(GetTraitTreeForSpec_Forever(specID), info.treeIDs[1])
    end,
  }
