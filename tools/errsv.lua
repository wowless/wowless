local product, filename = unpack(arg)

local data
do
  local env = {}
  setfenv(loadfile(filename), env)()
  data = env.WowlessLastTestFailures
  assert(not data.unfinished, data.unfinished)
end

local yaml = require('wowapi.yaml')
local write = require('pl.file').write

local getPatternValue = (function()
  local function constant(x)
    return function()
      return x
    end
  end
  local function mustnumber(x)
    return assert(tonumber(x))
  end
  local function parseliteral(x)
    return assert(loadstring('return ' .. x))()
  end
  local patterns = {
    {
      pattern = ': want nil, got (-?%d+)$',
      value = mustnumber,
    },
    {
      pattern = ': want true, got false$',
      value = constant(nil), -- TODO fix the addon
    },
    {
      pattern = ': want false, got true$',
      value = constant(true),
    },
    {
      pattern = ': want %-?%d+, got (-?%d+)$',
      value = mustnumber,
    },
    {
      pattern = ': want ".*", got "nil"$',
      value = constant(nil),
    },
    {
      pattern = ': want ".*", got nil$',
      value = constant(nil),
    },
    {
      pattern = ': want ".*", got (".*")$',
      value = parseliteral,
    },
    {
      pattern = ': want nil, got (".*")$',
      value = parseliteral,
    },
    {
      pattern = ': missing, has value (-?%d+)$',
      value = mustnumber,
    },
    {
      pattern = ': extra cvar$',
      value = constant(nil),
    },
    {
      pattern = ': missing cvar$',
      value = constant({}),
    },
    {
      pattern = ': missing key ".+" with value table: [0-9a-fA-Fx]+$',
      value = constant({}),
    },
    {
      pattern = ': missing key ".+" with value (.+)$',
      value = parseliteral,
    },
  }

  local function forwardValue(a1, ...)
    assert(select('#', ...) == 0)
    return a1
  end

  local function forwardMatch(fn, a1, ...)
    if a1 then
      return true, forwardValue(fn(a1, ...))
    end
  end

  return function(v)
    for _, p in ipairs(patterns) do
      local match, value = forwardMatch(p.value, v:match(p.pattern))
      if match then
        return true, value
      end
    end
    error(('no pattern matched %q'):format(v), 0)
  end
end)()

local function applyPatterns(tx, ty)
  for k, v in pairs(ty) do
    if type(v) == 'table' then
      if tx[k] == nil then
        tx[k] = {}
      end
      applyPatterns(tx[k], v)
    else
      local match, value = getPatternValue(v)
      if match then
        tx[k] = value
      end
    end
  end
end

if data.generated.impltests then
  for implname in pairs(data.generated.impltests) do
    if implname:match('^GetBuildInfo_') then
      local v = data.generated.impltests[implname].GetBuildInfo['3']
      local value = assert(loadstring('return ' .. assert(v:match('^want ".*", got (".*")$'))))()
      local bf = 'data/products/' .. product .. '/build.yaml'
      local build = yaml.parseFile(bf)
      build.date = value
      write(bf, yaml.pprint(build))
    end
  end
  local itb = data.generated.impltests.IsTestBuild
  if itb then
    local v = itb.IsTestBuild['1']
    local bf = 'data/products/' .. product .. '/build.yaml'
    local build = yaml.parseFile(bf)
    if v == 'want true, got false' then
      build.test = false
    else
      assert(v == 'want false, got true', v)
      build.test = true
    end
    write(bf, yaml.pprint(build))
  end
end

if data.generated.events then
  local isEventValid = data.generated.impltests
    and data.generated.impltests['C_EventUtils.IsEventValid']
    and data.generated.impltests['C_EventUtils.IsEventValid']['C_EventUtils.IsEventValid']
  local toRemove = {}
  for k, v in pairs(data.generated.events) do
    if
      v.RegisterEvent
      and not v.RegisterEventCallback
      and not v.RegisterEventCallbackGlobal
      and v.RegisterEvent['2']:find('Attempt to register unknown event \\"' .. k .. '\\"', 1, true)
      and isEventValid
      and isEventValid[k]
    then
      toRemove[k] = true
    end
  end
  if next(toRemove) then
    local fn = 'data/products/' .. product .. '/events.yaml'
    local events = yaml.parseFile(fn)
    for k in pairs(toRemove) do
      events[k] = nil
    end
    write(fn, yaml.pprint(events))
  end
end

if data.generated.gameTypeFilter then
  local fn = 'data/products/' .. product .. '/config.yaml'
  local config = yaml.parseFile(fn)
  local toccfg = config.toc
  for token, v in pairs(data.generated.gameTypeFilter) do
    local value = select(2, assert(getPatternValue(v)))
    if value == true then
      -- real client doesn't recognize this token as known-different; a
      -- single-token marker can't tell positive from unknown, so fall back
      -- to unknown
      toccfg.excludedgametypes[token] = nil
    else
      assert(value == nil, v)
      -- real client does recognize this token as known-different
      toccfg.excludedgametypes[token] = {}
      if toccfg.gametypealias == token then
        toccfg.gametypealias = nil
      end
    end
  end
  write(fn, yaml.pprint(config))
end

if data.tocnonpositive then
  -- the client chose a dash-suffixed toc over the bare one, so that suffix
  -- token is a toc suffix alias for this product
  local token = assert(data.tocnonpositive:match(': want "Bare", got "%-([^"]+)"$'), data.tocnonpositive)
  local fn = 'data/products/' .. product .. '/config.yaml'
  local config = yaml.parseFile(fn)
  assert(config.toc.tocsuffixalias == nil, config.toc.tocsuffixalias)
  config.toc.tocsuffixalias = token
  write(fn, yaml.pprint(config))
end

if data.generated.cvars then
  local cvarsfile = 'data/products/' .. product .. '/cvars.yaml'
  local cvars = yaml.parseFile(cvarsfile)
  for k, v in pairs(data.generated.cvars) do
    if type(v) == 'table' then
      for vk, vv in pairs(v) do
        cvars[k][vk] = select(2, assert(getPatternValue(vv)))
      end
    else
      cvars[k] = select(2, assert(getPatternValue(v)))
    end
  end
  write(cvarsfile, yaml.pprint(cvars))
end

if data.generated.globals then
  local gv = data.generated.globals
  local enumkey, enumtable, enumvalue
  if type(gv) == 'string' then
    enumkey = gv:match('^enums_set_in_framexml (.+) was not set$')
    enumtable, enumvalue = gv:match('^enum_values_set_in_framexml (.+)%.(.+) was not set$')
  end
  if enumkey then
    local cf = 'data/products/' .. product .. '/config.yaml'
    local config = yaml.parseFile(cf)
    config.addon.enums_set_in_framexml[enumkey] = nil
    write(cf, yaml.pprint(config))
  elseif enumtable then
    local cf = 'data/products/' .. product .. '/config.yaml'
    local config = yaml.parseFile(cf)
    config.addon.enum_values_set_in_framexml[enumtable][enumvalue] = nil
    write(cf, yaml.pprint(config))
  else
    local gf = 'data/products/' .. product .. '/globals.yaml'
    local g = yaml.parseFile(gf)
    local genum = gv.Enum
    gv.Enum = nil
    if genum then
      local ef = 'data/products/' .. product .. '/enums.yaml'
      local enums = yaml.parseFile(ef)
      local flatEnums = {}
      for k, v in pairs(enums) do
        flatEnums[k] = v.values
      end
      local frameXmlBases = {}
      for k in pairs(genum) do
        local base = k:match('^(.+)Meta$')
        if base then
          if genum[base] then
            genum[k] = nil
          elseif enums[base] and type(genum[k]) == 'string' and genum[k]:match(', got "nil"$') then
            genum[k] = nil
            frameXmlBases[base] = true
          end
        end
      end
      applyPatterns(flatEnums, genum)
      for k in pairs(genum) do
        if flatEnums[k] == nil then
          enums[k] = nil
        end
      end
      for k, v in pairs(flatEnums) do
        if not enums[k] then
          enums[k] = { values = v }
        end
      end
      for k in pairs(genum) do
        local ev = flatEnums[k]
        if type(ev) == 'table' and next(ev) == nil then
          ev.Placeholder = 1
        end
      end
      for base in pairs(frameXmlBases) do
        enums[base] = nil
      end
      write(ef, yaml.pprint(enums))
      if next(frameXmlBases) then
        local cf = 'data/products/' .. product .. '/config.yaml'
        local config = yaml.parseFile(cf)
        for base in pairs(frameXmlBases) do
          config.addon.enums_set_in_framexml[base] = {}
        end
        write(cf, yaml.pprint(config))
      end
    end
    applyPatterns(g, gv)
    write(gf, yaml.pprint(g))
  end
end

do
  local fn = 'data/products/' .. product .. '/apis.yaml'
  local apis = yaml.parseFile(fn)
  local cf = 'data/products/' .. product .. '/config.yaml'
  local config
  local configDirty = false
  local function overwrittenApis()
    config = config or yaml.parseFile(cf)
    configDirty = true
    return config.addon.overwritten_apis
  end
  for ns, nt in pairs(data.generated.apiNamespaces or {}) do
    if type(nt) == 'string' then
      if nt:match(': want nil, got table: 0x%x+$') then
        local pre = ns .. '.'
        local known = false
        for k in pairs(apis) do
          if k:sub(1, pre:len()) == pre then
            known = true
          end
        end
        if known then
          print('present ' .. ns)
        else
          -- The client has a namespace our spec lacks entirely. A placeholder
          -- puts the namespace in the spec so the next round walks it: its
          -- real functions come back as ~cfuncs "no true name" and the
          -- placeholder itself as missing, which removes it.
          apis[pre .. 'Placeholder'] = {}
        end
      elseif nt:match(': want "table", got "nil"$') then
        local pre = ns .. '.'
        for k in pairs(apis) do
          if k:sub(1, pre:len()) == pre then
            apis[k] = nil
          end
        end
      else
        error('unexpected string: ' .. nt)
      end
    elseif type(nt) == 'table' then
      for mn, mv in pairs(nt) do
        local funcname = ns .. '.' .. mn
        if type(mv) == 'string' then
          assert(mv:match(': want "function", got "nil"$'))
          apis[funcname] = nil
        elseif type(mv) == 'table' then
          assert(next(mv) == 'impltype')
          assert(next(mv, 'impltype') == nil)
          if mv.impltype:match(': want true, got false$') then
            overwrittenApis()[funcname] = nil
          elseif mv.impltype:match(': want false, got true$') then
            -- A Lua function here could mean a real C API shadowed by a Lua wrapper
            -- (belongs in overwritten_apis) or just a Lua-implemented stub with no C
            -- API underneath (does not). We can't tell which from here.
            print('lua function: ' .. funcname)
          else
            error('unexpected error on ' .. funcname)
          end
        else
          error('unexpected type for ' .. ns .. '.' .. mn)
        end
      end
    else
      error('unexpected type for ' .. ns)
    end
  end
  write(fn, yaml.pprint(apis))
  if configDirty then
    write(cf, yaml.pprint(config))
  end
end

do
  local fn = 'data/products/' .. product .. '/apis.yaml'
  local apis = yaml.parseFile(fn)
  local cf = 'data/products/' .. product .. '/config.yaml'
  local config
  local configDirty = false
  local function overwrittenApis()
    config = config or yaml.parseFile(cf)
    configDirty = true
    return config.addon.overwritten_apis
  end
  for k, v in pairs(data.generated.globalApis or {}) do
    if type(v) == 'string' then
      assert(v:match(': want "function", got "nil"$'))
      apis[k] = nil
    elseif type(v) == 'table' then
      assert(next(v) == 'impltype', ('%q: expected impltype, got %q'):format(k, next(v)))
      assert(next(v, 'impltype') == nil)
      if v.impltype:match(': want true, got false$') then
        overwrittenApis()[k] = nil
      elseif v.impltype:match(': want false, got true$') then
        apis[k] = nil
      else
        error(k)
      end
    else
      error('invalid type at globalApi ' .. k)
    end
  end
  write(fn, yaml.pprint(apis))
  if configDirty then
    write(cf, yaml.pprint(config))
  end
end

if data.generated['~cfuncs'] then
  local fn = 'data/products/' .. product .. '/apis.yaml'
  local apis = yaml.parseFile(fn)
  local df = 'data/products/' .. product .. '/docs.yaml'
  local docs = yaml.parseFile(df)
  local docsDirty = false
  for k, v in pairs(data.generated['~cfuncs']) do
    local names = {}
    for name in k:gmatch('"([^"]*)"') do
      table.insert(names, name)
    end
    if v:match(': no true name$') then
      assert(#names == 1, k)
      apis[names[1]] = {}
      -- The client has it, so docs.yaml listing it as extra is wrong; the
      -- next docs run fills in its documented signature.
      local extras = docs.lies and docs.lies.extra_apis
      if extras and extras[names[1]] then
        extras[names[1]] = nil
        docsDirty = true
      end
    elseif v:match(': multiple true names$') then
      local namespaced, aliases = {}, {}
      for _, name in ipairs(names) do
        if name:find('%.') then
          table.insert(namespaced, name)
        else
          table.insert(aliases, name)
        end
      end
      local nsapi = #namespaced == 1 and apis[namespaced[1]]
      local hasStub = false
      for _, o in ipairs(nsapi and nsapi.outputs or {}) do
        if o.stub ~= nil then
          hasStub = true
        end
      end
      if #namespaced == 1 and #aliases == #names - 1 and nsapi and not nsapi.impl and not hasStub then
        for _, name in ipairs(aliases) do
          apis[name] = nil
        end
      else
        print('multiple true names: ' .. table.concat(names, ', '))
      end
    else
      error('unexpected cfuncs error: ' .. v)
    end
  end
  write(fn, yaml.pprint(apis))
  if docsDirty then
    write(df, yaml.pprint(docs))
  end
end

if data.luaobjects and data.luaobjects.types then
  local fn = 'data/products/' .. product .. '/luaobjects.yaml'
  local luaobjects = yaml.parseFile(fn)
  for k, v in pairs(data.luaobjects.types) do
    if type(v) == 'string' then
      local suffix = ': ' .. k
      assert(v:sub(-#suffix) == suffix, k)
      assert(not luaobjects[k].virtual, k)
      luaobjects[k].virtual = true
    end
  end
  write(fn, yaml.pprint(luaobjects))
end

do
  local fn = 'data/products/' .. product .. '/uiobjects.yaml'
  local uiobjects
  local dirty = false
  for k, v in pairs(data.generated.uiobjects or {}) do
    if v.methods then
      for mk, mv in pairs(v.methods) do
        if k == 'GameTooltip' and mv:match(': missing$') then
          uiobjects = uiobjects or yaml.parseFile(fn)
          assert(uiobjects[k].methods[mk] == nil, mk)
          uiobjects[k].methods[mk] = {}
          dirty = true
        elseif mv:match(': missing$') or mv:match(': product disabled: want "nil", got "function"') then
          print('add ' .. k .. '.' .. mk)
        elseif mv:match(': want "function", got "nil"$') then
          print('delete ' .. k .. '.' .. mk)
        else
          error('weird error for ' .. k .. '.' .. mk)
        end
      end
    end
  end
  if dirty then
    write(fn, yaml.pprint(uiobjects))
  end
end
