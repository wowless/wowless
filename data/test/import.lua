local T, import = ...
local nomodule = 'Invalid import: No module with that name exists'
local values = {
  addon = { name = T.addonName, value = nil },
  addon_file = { name = T.addonName .. '.import', value = 'x' },
  addon_file_lower = { name = T.addonName:lower() .. '.import', value = 'x' },
  addon_file_upper = { name = T.addonName .. '.IMPORT', value = 'x' },
  dependency = { name = 'WowlessImportDep.module', value = 'd' },
  dependency_subdir = { name = 'WowlessImportDep.sub.inner', value = 'inner' },
  late_file = { name = T.addonName .. '.lateimport', value = 'y' },
  no_return_file = { name = T.addonName .. '.statemachine', value = nil },
  nondependency = { name = 'WowlessImportNonDep.module', value = 'nondep' },
  transitive_dependency = { name = 'WowlessImportTransitive.module', value = 'transitive' },
}
local errors = {
  bare = { err = nomodule, name = 'import' },
  extension = { err = nomodule, name = T.addonName .. '.import.lua' },
  interface_path = { err = nomodule, name = 'Interface.AddOns.' .. T.addonName .. '.import' },
  missing_file = { err = nomodule, name = T.addonName .. '.nonexistent' },
  addon_dot = { err = nomodule, name = T.addonName .. '.' },
  bare_dependency = { err = nomodule, name = 'WowlessImportDep' },
  relative = { err = 'Invalid import: Can\'t perform a relative import from a non-module', name = '.import' },
  slash_path = { err = nomodule, name = 'Interface/AddOns/' .. T.addonName .. '/import.lua' },
}
local tests = {}
for name, case in pairs(values) do
  tests[name] = function()
    return T.match(1, case.value, import(case.name))
  end
end
for name, case in pairs(errors) do
  tests[name] = function()
    return T.match(2, false, case.err, pcall(import, case.name))
  end
end
-- Blizzard_GamepadInputStack loads Secure.lua into the secure environment and init.lua into the
-- global one; each environment has its own modules.
local inputstack = 'Blizzard_GamepadInputStack'
if T.env.C_AddOns.IsAddOnLoaded(inputstack) then
  tests.environment_registries = function()
    return {
      bare = function()
        return T.match(1, 'table', type(import(inputstack)))
      end,
      init = function()
        return T.match(1, import(inputstack), import(inputstack .. '.Init'))
      end,
      secure = function()
        return T.match(2, false, nomodule, pcall(import, inputstack .. '.Secure'))
      end,
    }
  end
end
return tests
