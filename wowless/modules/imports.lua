return function(addons, env)
  local nomodule = 'Invalid import: No module with that name exists'
  local nodependency = 'Invalid import: Modules from other addons may only be imported if the calling addon has a '
    .. 'direct dependency on the addon being imported'
  local nonmodule = 'Invalid import: Can\'t perform a relative import from a non-module'
  local outsideaddon = 'Invalid import: Relative imports may only be used within the same addon'

  -- One registry per environment a file can load into: lowercase addon name -> { [lowercase module path] = { value } }.
  local registries = { global = {}, secure = {} }

  -- Chunk name of each Lua file of an addon that has started loading -> { addon = lowercase addon name,
  -- dir = lowercase module directory }. Matched exactly, as the client does.
  local moduleFiles = {}

  -- Called before a Lua file at vpath runs as part of the addon whose directory is addonRoot. Returns its
  -- module path, or nil if it is not a module (it lies outside addonRoot).
  local function StartFile(addonName, addonRoot, vpath)
    local rel = vpath:sub(1, #addonRoot + 1) == addonRoot .. '/'
      and vpath:sub(#addonRoot + 2):match('^(.*)%.[lL][uU][aA]$')
    if not rel then
      return nil
    end
    local modpath = rel:lower():gsub('/', '.')
    moduleFiles['@' .. vpath] = { addon = addonName:lower(), dir = modpath:match('^(.*)%.') }
    return modpath
  end

  -- Called after a run of a module file completes, with its first return value. The latest completed run's
  -- value is the one import returns, from the registry of the environment the file ran in.
  local function FinishFile(addonName, modpath, secure, value)
    local registry = registries[secure and 'secure' or 'global']
    local key = addonName:lower()
    registry[key] = registry[key] or {}
    registry[key][modpath] = { value }
  end

  local function isDirectDependency(addonName, otherName)
    local addon = assert(addons.addons[addonName], addonName)
    for _, deps in ipairs({ addon.deps, addon.optionaldeps }) do
      for _, dep in ipairs(deps) do
        if dep.name:lower() == otherName then
          return true
        end
      end
    end
    return false
  end

  local function Import(name)
    -- The immediate caller (level 3, above this function and the C stub): its chunk says which module
    -- file (if any) is importing, and its environment says which registry to look in. Errors are raised
    -- at its level too, so they carry its location when it is a Lua function.
    local info = debug.getinfo(3, 'Sf')
    local caller = info and moduleFiles[info.source]
    local registry = registries[info and getfenv(info.func) == env.secureenv and 'secure' or 'global']
    name = name:lower()
    local addonName, modpath
    local dots, rest = name:match('^(%.+)(.*)$')
    if dots then
      if not caller then
        error(nonmodule, 3)
      end
      addonName = caller.addon
      local dirs = {}
      for dir in (caller.dir or ''):gmatch('[^.]+') do
        table.insert(dirs, dir)
      end
      for _ = 2, #dots do
        if #dirs == 0 then
          error(outsideaddon, 3)
        end
        table.remove(dirs)
      end
      table.insert(dirs, rest)
      modpath = table.concat(dirs, '.')
    else
      addonName, modpath = name:match('^([^.]*)%.(.*)$')
      if not addonName then
        -- A bare addon name means that addon's root Init.lua.
        addonName, modpath = name, 'init'
      end
    end
    if caller and caller.addon ~= addonName and not isDirectDependency(caller.addon, addonName) then
      error(nodependency, 3)
    end
    local mods = registry[addonName]
    local value = mods and mods[modpath]
    if not value then
      error(nomodule, 3)
    end
    return value[1]
  end

  return {
    FinishFile = FinishFile,
    Import = Import,
    StartFile = StartFile,
  }
end
