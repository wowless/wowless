local addonName, G = ...
if not _G.import then
  return
end

local assertEquals = G.assertEquals
local match = G.match

-- Each case names a module and expects either a value or an error (a key into errors below).
local toplevel = {
  absolute = { name = addonName .. '.import', value = 'x' },
  absolute_later = { name = addonName .. '.lateimport', err = 'nomodule' },
  bare_dependency = { name = 'WowlessImportDep', err = 'nomodule' },
  bare_nondependency = { name = 'WowlessImportNonDep', err = 'nodependency' },
  bare_optional = { name = 'WowlessImportOptional', value = 'optinit' },
  bare_self = { name = addonName },
  dependency = { name = 'WowlessImportDep.module', value = 'd' },
  dependency_subdir = { name = 'WowlessImportDep.sub.inner', value = 'inner' },
  nondependency = { name = 'WowlessImportNonDep.module', err = 'nodependency' },
  optional_dependency = { name = 'WowlessImportOptional.module', value = 'optional' },
  optional_init = { name = 'WowlessImportOptional.init', value = 'optinit' },
  relative = { name = '.import', value = 'x' },
  relative_later = { name = '.lateimport', err = 'nomodule' },
  relative_missing = { name = '.nonexistent', err = 'nomodule' },
  transitive_dependency = { name = 'WowlessImportTransitive.module', err = 'nodependency' },
}

local function capture(...)
  return { n = select('#', ...), ... }
end

-- Captured here, while this file is loading: after import.lua and this
-- addon's dependencies, before lateimport.lua, and before any addon that
-- sorts after this one.
for _, case in pairs(toplevel) do
  case.actual = capture(pcall(function()
    return _G.import(case.name)
  end))
end
-- WowlessImportDep/sub/outer.lua returns its own cases, captured while it was loading.
local outer = capture(pcall(function()
  return _G.import('WowlessImportDep.sub.outer')
end))

G.testsuite.import = function()
  local errors = {
    nodependency = 'Invalid import: Modules from other addons may only be imported if the calling addon has a '
      .. 'direct dependency on the addon being imported',
    nomodule = 'Invalid import: No module with that name exists',
    outsideaddon = 'Invalid import: Relative imports may only be used within the same addon',
  }
  -- where is the location prefix of the line that called import for these cases.
  local function mktests(cases, where)
    local tests = {}
    for name, case in pairs(cases) do
      tests[name] = function()
        local actual = case.actual
        if case.err then
          return match(2, false, where .. assert(errors[case.err], case.err), unpack(actual, 1, actual.n))
        end
        return match(2, true, case.value, unpack(actual, 1, actual.n))
      end
    end
    return tests
  end
  return {
    -- From this module file, calls whose immediate caller is not module code skip the dependency check.
    nonmodule_callers = function()
      local name = 'WowlessImportNonDep.module'
      return mktests({
        loadstring = {
          actual = capture(pcall(loadstring(('return import(%q)'):format(name)))),
          value = 'nondep',
        },
        pcall = { actual = capture(pcall(_G.import, name)), value = 'nondep' },
      })
    end,
    outer = function()
      assertEquals(2, outer.n)
      assertEquals(true, outer[1])
      return mktests(outer[2], 'Interface/AddOns/WowlessImportDep/sub/outer.lua:18: ')
    end,
    toplevel = function()
      return mktests(toplevel, 'Interface/AddOns/Wowless/importtests.lua:37: ')
    end,
  }
end
