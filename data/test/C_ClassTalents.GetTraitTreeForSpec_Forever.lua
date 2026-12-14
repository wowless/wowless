local T, GetTraitTreeForSpec_Forever = ...
local cases = {
  default = { spec = 1493, tree = nil },
  druid = { spec = 1484, tree = 1089 },
  hunter = { spec = 1485, tree = 1091 },
  mage = { spec = 1482, tree = 1112 },
  paladin = { spec = 1486, tree = 1100 },
  priest = { spec = 1487, tree = 1114 },
  rogue = { spec = 1488, tree = 1111 },
  shaman = { spec = 1489, tree = 1082 },
  warlock = { spec = 1490, tree = 1116 },
  warrior = { spec = 1491, tree = 1117 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.tree, GetTraitTreeForSpec_Forever(case.spec))
  end
end
return T.wowless and T.wowless.lite and {} or tests
