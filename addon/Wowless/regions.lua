local _, G = ...
local assertEquals = _G.assertEquals

-- Checks the regions of the frames that tools/gentest.lua generates from
-- xml.yaml against the order and anchors that it expects, which are KeyValues.
G.testsuite.regions = function()
  local tests = {}
  for _, f in ipairs({ _G.WowlessGeneratedRegionTests:GetChildren() }) do
    tests[f:GetObjectType()] = function()
      local names = {}
      for k, v in pairs(f) do
        names[v] = k
      end
      local subtests = {
        order = function()
          local t = {}
          for _, r in ipairs({ f:GetRegions() }) do
            table.insert(t, names[r] or 'unnamed')
          end
          assertEquals(f.expectedOrder, table.concat(t, ' '))
        end,
      }
      for region in f.expectedOrder:gmatch('%S+') do
        local expected = f[region .. 'Anchors']
        if expected then
          subtests[region .. ' anchors'] = function()
            local t = {}
            for i = 1, f[region]:GetNumPoints() do
              table.insert(t, names[select(2, f[region]:GetPoint(i))] or 'unnamed')
            end
            assertEquals(expected, table.concat(t, ' '))
          end
        end
      end
      for _, kid in ipairs({ f:GetChildren() }) do
        subtests[names[kid] .. ' seen'] = function()
          assertEquals(kid.expectedSeen, kid.seen)
        end
      end
      return subtests
    end
  end
  return tests
end
