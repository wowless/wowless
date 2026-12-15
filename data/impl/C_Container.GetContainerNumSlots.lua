-- Wowless models a character with only a backpack: no other bag is
-- equipped, so no other container has slots.
return function(containerIndex)
  return containerIndex == 0 and 16 or 0 -- Enum.BagIndex.Backpack
end
