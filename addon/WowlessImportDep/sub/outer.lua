local addonName = ...
local function capture(...)
  return { n = select('#', ...), ... }
end
-- Cases in the shape Wowless/importtests.lua interprets, captured while this file loads.
local cases = {
  absolute = { name = addonName .. '.sub.inner', value = 'inner' },
  direct_dependency = { name = 'WowlessImportTransitive.module', value = 'transitive' },
  parent_escape = { name = '...inner', err = 'outsideaddon' },
  parent_later = { name = '..module', err = 'nomodule' },
  parent_sibling = { name = '..sub.inner', value = 'inner' },
  relative_nested = { name = '.sub.inner', err = 'nomodule' },
  relative_root = { name = '.module', err = 'nomodule' },
  relative_sibling = { name = '.inner', value = 'inner' },
}
for _, case in pairs(cases) do
  case.actual = capture(pcall(function()
    return _G.import(case.name)
  end))
end
return cases
