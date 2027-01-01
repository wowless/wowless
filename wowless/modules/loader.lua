return function(addons, datalua, envmodule, events, loadercfg, log, vfs, xmleval)
  local genv = envmodule.genv
  local SendEvent = events.SendEvent

  local rootDir = loadercfg.rootDir
  local product = datalua.product
  assert(product, 'loader requires a product')
  local otherAddonDirs = loadercfg.otherAddonDirs or {}
  local signedAddonDirs = loadercfg.signedAddonDirs or {}

  local path = require('path')

  -- The client ignores SuppressLocalTableRef in insecure addons.
  local function newLocalTable(addon)
    return not (addon.signed and addon.attrs.SuppressLocalTableRef == '1') and {} or nil
  end

  -- Loads a file named by a path relative to the addon's directory, as
  -- written in its toc.
  local function forAddon(addon, addonEnv, useSecureEnv, scriptsOnly)
    -- Unsigned addon code loads tainted with the addon's name.
    local taint = not addon.signed and addon.name or nil
    return function(relpath)
      return xmleval.LoadFile(
        addon.name,
        addonEnv,
        addon.dir,
        useSecureEnv,
        taint,
        addon.dir,
        relpath,
        nil,
        scriptsOnly
      )
    end
  end

  -- Duplicate TOC listings are reported as part of the load.
  local QueueDuplicateFileLoad = datalua.config.runtime.duplicatefileload and xmleval.QueueOperationError

  local toccfg = datalua.config.toc
  local tocutil = require('wowless.toc')
  local tocsuffixes = tocutil.suffixes(toccfg)

  -- tocDir is the addon's vpath; the toc's file names stay relative to it.
  local function resolveTocDir(tocDir)
    log(1, 'resolving %s', tocDir)
    local base = path.basename(tocDir)
    for _, suffix in ipairs(tocsuffixes) do
      local content, tocFile = vfs.Read(tocDir, base .. suffix .. '.toc')
      if content then
        log(1, 'using toc %s', tocFile)
        return tocutil.parse(toccfg, content)
      end
    end
    log(1, 'no valid toc for %s', tocDir)
    return nil
  end

  -- Returns the bindings file's path relative to tocDir.
  local function resolveBindingsXml(tocDir)
    log(1, 'resolving bindings for %s', tocDir)
    for _, suffix in ipairs(tocsuffixes) do
      local relpath = 'Bindings' .. suffix .. '.xml'
      local content, bindingsFile = vfs.Read(tocDir, relpath)
      if content then
        log(1, 'using bindings %s', bindingsFile)
        return relpath
      end
    end
    log(1, 'no valid bindings for %s', tocDir)
    return nil
  end

  local addonData = addons.addons

  local gtstate = tocutil.gametypestate(toccfg)

  local function isLoadable(addon)
    local a = datalua.cvars.agentuid.default
    if addon.attrs.OnlyBetaAndPTR == '1' and a ~= 'wow_ptr' and a ~= 'wow_beta' then
      return false
    end
    if addon.attrs.AllowLoad and addon.attrs.AllowLoad:lower() == 'glue' then
      return false
    end
    if not addon.attrs.AllowLoadGameType then
      return true
    end
    for gt in string.gmatch(addon.attrs.AllowLoadGameType, '[^, ]+') do
      if gtstate[gt] then
        return true
      end
    end
    return false
  end

  local function initAddons()
    local lfs = require('lfs')
    local function maybeAdd(dir, signed)
      local name = path.basename(dir)
      local key = name:lower()
      if not addonData[key] then
        local addon = resolveTocDir(dir)
        if addon then
          addon.name = name
          addon.signed = signed
          addon.dir = dir
          addon.revwiths = {}
          addon.bindings = resolveBindingsXml(dir)
          addon.onlysecure = signed and addon.attrs.UseSecureEnvironment == '1'
          addon.loadfirst = signed and (addon.onlysecure or addon.attrs.LoadFirst == '1')
          addon.loadondemand = addon.attrs.LoadOnDemand == '1'
          addon.loadable = isLoadable(addon)
          addon.env = newLocalTable(addon)
          addonData[key] = addon
          table.insert(addonData, addon)
        end
      end
    end
    local function isdir(d)
      return lfs.attributes(d, 'mode') == 'directory'
    end
    -- Every addon directory beside each of otherAddonDirs is mounted at
    -- Interface/AddOns (see vfs.lua), so it is loadable too.
    local function maybeAddAll(dir)
      if isdir(dir) then
        for d in lfs.dir(dir) do
          if d ~= '.' and d ~= '..' and isdir(path.join(dir, d)) then
            maybeAdd('Interface/AddOns/' .. d)
          end
        end
      end
    end
    -- Lines of these lists name toc files by vpath, e.g.
    -- Interface\AddOns\Foo\Foo.toc.
    local function maybeAddList(listname, filter)
      local content = assert(vfs.Read('Interface', listname), listname)
      for tocpath in content:gmatch('[^\r\n]+') do
        if filter(tocpath) then
          maybeAdd(assert(tocpath:gsub('\\', '/'):match('^(.*)/'), tocpath), true)
        end
      end
    end
    if rootDir then
      maybeAddList('ui-toc-list.txt', function()
        return true
      end)
      maybeAddList('ui-gen-addon-list.txt', function(tocpath)
        return tocpath:sub(-4) == '.toc'
      end)
    end
    for _, d in ipairs(signedAddonDirs) do
      maybeAdd('Interface/AddOns/' .. path.basename(d), true)
    end
    for _, d in ipairs(otherAddonDirs) do
      local dir = path.dirname(d)
      maybeAddAll(dir == '' and '.' or dir)
    end
    local allrevdeps = {}
    for _, addon in ipairs(addonData) do
      allrevdeps[addon] = {}
    end
    local q = {}
    for _, addon in ipairs(addonData) do
      for _, depname in ipairs(addon.deps) do
        local dep = addonData[depname:lower()]
        if not dep then
          addon.loadable = false
        else
          allrevdeps[dep][addon] = true
        end
      end
      if not addon.loadable then
        table.insert(q, addon)
      end
    end
    while #q > 0 do
      local bad = table.remove(q)
      for revdep in pairs(allrevdeps[bad]) do
        if revdep.loadable then
          revdep.loadable = false
          table.insert(q, revdep)
        end
      end
    end
    local loadables = {}
    for _, addon in ipairs(addonData) do
      if not addon.loadable then
        log(1, 'addon %q is not loadable', addon.name)
      else
        table.insert(loadables, addon)
      end
    end
    for _, addon in ipairs(loadables) do
      local deps = {}
      for _, depname in ipairs(addon.deps) do
        table.insert(deps, (assert(addonData[depname:lower()], depname)))
      end
      addon.deps = deps
      local optionaldeps = {}
      for _, depname in ipairs(addon.optionaldeps) do
        local dep = addonData[depname:lower()]
        if not dep then
          log(1, 'skipping unknown addon %q in optional deps of %q', depname, addon.name)
        elseif not dep.loadable then
          log(1, 'skipping unloadable addon %q in optional deps of %q', depname, addon.name)
        else
          table.insert(optionaldeps, dep)
        end
      end
      addon.optionaldeps = optionaldeps
      for name in string.gmatch(addon.attrs.LoadWith or '', '[^, ]+') do
        local dep = addonData[name:lower()]
        if not dep then
          log(1, 'skipping unknown addon %q in LoadWith of %q', name, addon.name)
        elseif not dep.loadable then
          log(1, 'skipping unloadable addon %q in LoadWith of %q', name, addon.name)
        else
          table.insert(dep.revwiths, addon)
        end
      end
    end
    return loadables
  end

  local function doLoadAddon(addon, forceSecure)
    local addonName = addon.name
    assert(addon.loadable, addonName)
    if forceSecure then
      if not addon.loaded then
        log(1, 'UseSecureEnvironment dep addon %s not yet loaded insecurely, loading', addonName)
        doLoadAddon(addon, false)
      end
      if addon.secdeploaded then
        log(1, 'UseSecureEnvironment dep addon %s is already loaded, skipping', addonName)
        return
      end
      if addon.secdeploadattempted then
        log(1, 'UseSecureEnvironment dep addon %s has a load pending already, skipping', addonName)
        return
      end
      addon.secdeploadattempted = true
    else
      if addon.loaded then
        log(1, 'addon %s is already loaded, skipping', addonName)
        return
      end
      if addon.loadattempted then
        log(1, 'addon %s has a load pending already, skipping', addonName)
        return
      end
      addon.loadattempted = true
    end
    local useSecureEnv = forceSecure or addon.onlysecure
    log(1, 'loading addon dependencies for %s', addonName)
    for _, dep in ipairs(addon.deps) do
      doLoadAddon(dep, useSecureEnv)
    end
    for _, dep in ipairs(addon.optionaldeps) do
      doLoadAddon(dep, useSecureEnv)
    end
    local kindstr = forceSecure and ' (secure dependency)' or useSecureEnv and ' (secure)' or ''
    log(1, 'loading addon files for %s%s', addonName, kindstr)
    local loadAddonFile = forAddon(addon, addon.env, useSecureEnv, forceSecure)
    local firstlines = {}
    for _, file in ipairs(addon.files) do
      -- Separators and .. segments are normalized; case is not.
      -- path.normalize emits the host separator, so convert to / after.
      local tocpath = path.normalize('/' .. file.name):sub(2):gsub('\\', '/')
      local firstline = firstlines[tocpath]
      if not firstline then
        firstlines[tocpath] = file.line
      elseif QueueDuplicateFileLoad then
        local fname = ('Interface/AddOns/%s/%s'):format(addonName, tocpath)
        QueueDuplicateFileLoad(
          ('Duplicate File Load Detected. [%s] first loaded at [UnknownFile:%d]'):format(fname, firstline)
        )
      end
      if useSecureEnv and file.AllowLoadEnvironment == 'global' then
        log(1, 'skipping %s because LoadEnvironment="secure" and AllowLoadEnvironment="global"', file.name)
      elseif addon.bootstrapped and file.Bootstrap then
        log(1, 'skipping %s because it was bootstrapped', file.name)
      elseif useSecureEnv and file.LoadIntoEnvironment == 'global' then
        log(1, 'loading secure %s in global env', file.name)
        forAddon(addon, addon.env, false, forceSecure)(file.name)
      elseif not useSecureEnv and file.LoadIntoEnvironment == 'secure' then
        log(1, 'loading insecure %s in secureenv', file.name)
        forAddon(addon, addon.env, true)(file.name)
      else
        loadAddonFile(file.name)
      end
    end
    if addon.bindings then
      forAddon(addon, addon.env, useSecureEnv)(addon.bindings)
      SendEvent('UPDATE_BINDINGS')
    end
    xmleval.LoadSavedVariables(
      addonName,
      addon.env,
      useSecureEnv,
      not addon.signed and addonName or nil,
      ('out/%s/SavedVariables/%s.lua'):format(product, addonName)
    )
    if forceSecure then
      addon.secdeploaded = true
    else
      addon.loaded = true
    end
    log(1, 'done loading %s%s', addonName, kindstr)
    SendEvent('ADDON_LOADED', addonName, not not addon.bindings)
    for _, revwith in ipairs(addon.revwiths) do
      log(1, 'processing LoadWith %q -> %q', addonName, revwith.name)
      doLoadAddon(revwith)
    end
  end

  local function doBootstrap(addon)
    local function dolog(...)
      log(1, 'bootstrap %s: %s', addon.name, string.format(...))
    end
    if not addon.loadondemand then
      dolog('skipping, not loadondemand')
      return
    elseif addon.loaded then
      dolog('skipping, already loaded')
      return
    elseif addon.bootstrapped then
      dolog('skipping, already bootstrapped')
      return
    elseif addon.bootstrapping then
      dolog('skipping, already bootstrapping')
      return
    end
    assert(not addon.onlysecure, addon.name)
    addon.bootstrapping = true
    dolog('bootstrapping')
    for _, dep in ipairs(addon.deps) do
      dolog('bootstrapping required dependency %s', dep.name)
      doBootstrap(dep)
    end
    for _, dep in ipairs(addon.optionaldeps) do
      dolog('bootstrapping optional dependency %s', dep.name)
      doBootstrap(dep)
    end
    local loadAddonFile = forAddon(addon, newLocalTable(addon))
    for _, file in ipairs(addon.files) do
      if file.Bootstrap then
        dolog('loading bootstrap file %s', file.name)
        loadAddonFile(file.name)
      end
    end
    addon.bootstrapped = true
    dolog('bootstrapped')
  end

  local function loadAddon(addonName)
    local addon = addonData[addonName:lower()]
    if not addon then
      return false, 'MISSING'
    elseif not addon.loadable then
      return false, 'LOAD_FAILED'
    else
      -- An on-demand load is an operation of its own.
      xmleval.RunOperation(doLoadAddon, addon)
      xmleval.RaisePendingError('LoadAddOn(): ')
      return true, nil
    end
  end

  local function loadAddons()
    local loadables = initAddons()
    log(1, 'loading loadfirst/secureenv framexml addons')
    for _, addon in ipairs(loadables) do
      if addon.loadfirst then
        doLoadAddon(addon)
      end
    end
    log(1, 'loading remaining framexml addons')
    for _, addon in ipairs(loadables) do
      if not addon.loaded and addon.signed then
        (addon.loadondemand and doBootstrap or doLoadAddon)(addon)
      end
    end
    log(1, 'loading non-framexml addons')
    local unsigned = {}
    for _, addon in ipairs(loadables) do
      if not addon.signed then
        table.insert(unsigned, addon)
      end
    end
    table.sort(unsigned, function(a, b)
      return a.name:lower() < b.name:lower()
    end)
    for _, addon in ipairs(unsigned) do
      if not addon.loaded then
        (addon.loadondemand and doBootstrap or doLoadAddon)(addon)
      end
    end
    log(1, 'done loading addons')
  end

  local function saveAllVariables()
    local w = require('tools.prettywrite')
    for _, v in pairs(addonData) do
      if v.loaded then
        local t = {}
        for _, attr in ipairs({ 'savedvariables', 'savedvariablespercharacter' }) do
          for _, var in ipairs(v[attr] or {}) do
            local val = genv[var]
            if val ~= nil then
              table.insert(t, var)
              table.insert(t, ' = ')
              table.insert(t, type(val) == 'table' and w(val) or tostring(val))
              table.insert(t, '\n')
            end
          end
        end
        if next(t) then
          local fn = ('out/%s/SavedVariables/%s.lua'):format(product, v.name)
          assert(require('pl.dir').makepath(path.dirname(fn)))
          assert(require('pl.file').write(fn, table.concat(t)))
        end
      end
    end
  end

  return {
    loadAddon = loadAddon,
    loadAddons = loadAddons,
    saveAllVariables = saveAllVariables,
  }
end
