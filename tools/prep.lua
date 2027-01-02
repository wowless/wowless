local args = (function()
  local parser = require('argparse')()
  parser:argument('product', 'product to fetch')
  parser:option('--sqls', 'sqls file')
  parser:option('-o --output', 'output file')
  parser:option('--coutput', 'C stubs output file'):count('1')
  return parser:parse()
end)()

local deps = {} -- accumulated during runtime

local function parseYaml(f)
  deps[f] = true
  return (assert(require('wowapi.yaml').parseFile(f)))
end
local function readFile(f)
  deps[f] = true
  return (assert(require('pl.file').read(f)))
end
local computeEnumMeta = require('tools.enum').computeMeta
local prettywrite = require('tools.prettywrite')
local Mixin = require('wowless.util').mixin
local xmlutil = require('wowless.xmlutil')
local sorted = require('pl.tablex').sort

local product = args.product
local globals = parseYaml('data/products/' .. product .. '/globals.yaml')
local structures = parseYaml('data/products/' .. product .. '/structures.yaml')
local stringenums = parseYaml('data/products/' .. product .. '/stringenums.yaml')

local enums = {}
do
  local metafix = parseYaml('data/products/' .. product .. '/config.yaml').runtime.enummetafix
  for name, enum in pairs(parseYaml('data/products/' .. product .. '/enums.yaml')) do
    enums[name] = enum.values
    enums[name .. 'Meta'] = computeEnumMeta(enum.values, metafix)
  end
end
globals.Enum = enums

local function valstr(value)
  local ty = type(value)
  if ty == 'number' or ty == 'boolean' then
    return tostring(value)
  elseif ty == 'string' then
    return string.format('%q', value)
  elseif ty == 'table' then
    return prettywrite(value, true)
  else
    error('unsupported stub value type ' .. ty)
  end
end

local function dispatch(t, u, ...)
  if type(u) == 'string' then
    return assert(t[u], u)(...)
  else
    local uk, uv = next(u)
    assert(next(u, uk) == nil, uk)
    return assert(t[uk], uk)(uv, ...)
  end
end

local sqlcfg = parseYaml(args.sqls)
local sqls = {}
local function ensuresql(k)
  if not sqls[k] then
    local sql = assert(sqlcfg[k], k)
    sqls[k] = {
      sql = sql.text,
      table = sql.config.table,
      type = sql.config.type,
    }
  end
end

local function safename(s)
  return s:gsub('[%.:]', '_')
end

local implimpls = {
  delegate = function(impl)
    return {
      impl = 'return debug.newcfunction(' .. impl .. ')',
      nowrap = true,
    }
  end,
  directsql = function(impl)
    ensuresql(impl)
    return {
      impl = 'return (...)',
      sqls = { impl },
    }
  end,
  directsqlornil = function(impl)
    ensuresql(impl)
    return {
      impl = 'local sql = ...\nreturn function(...)\n  return sql(...) or nil\nend',
      sqls = { impl },
    }
  end,
  impl = function(impl, name)
    local modules = {}
    for m in sorted(impl.modules or {}) do
      table.insert(modules, m)
    end
    for _, sql in ipairs(impl.sqls or {}) do
      ensuresql(sql)
    end
    local src = 'data/impl/' .. name .. '.lua'
    return {
      impl = readFile(src),
      modules = modules,
      sqls = impl.sqls,
      src = '@./' .. src,
    }
  end,
  luadelegate = function(impl, name)
    local fmt = 'return require(%q)[%q]'
    return {
      impl = fmt:format(impl.module, impl['function'] or name),
      nowrap = impl.nowrap,
    }
  end,
  moduledelegate = function(impl, name)
    return {
      impl = ('return (...)[%q]'):format(impl['function'] or name),
      modules = { impl.name },
      nobubblewrap = impl.nobubblewrap,
      nowrap = impl.nowrap,
    }
  end,
  stdlib = function(path)
    return {
      impl = 'return ' .. path,
      nowrap = true,
    }
  end,
}
local implcfg = parseYaml('data/impl.yaml')
local impls = {}
local function ensureimpl(k)
  if not impls[k] then
    local cfg = assert(implcfg[k], k)
    impls[k] = dispatch(implimpls, cfg, k)
  end
  return impls[k]
end

local eventcfg = parseYaml('data/products/' .. product .. '/events.yaml')
local events = {}
for k, v in pairs(eventcfg) do
  events[k] = {
    callback = v.callback,
    noscript = v.noscript,
    nullary = not next(v.payload) or nil,
    restricted = v.restricted,
  }
end

local uiobjectdata = parseYaml('data/products/' .. product .. '/uiobjects.yaml')
local uitype_bits = {}
do
  local i = 0
  for name in sorted(uiobjectdata) do
    uitype_bits[name] = i
    i = i + 1
  end
end
local uitype_ancestors = {}
local function computeAncestors(k)
  if uitype_ancestors[k] then
    return uitype_ancestors[k]
  end
  local ancestors = {}
  local bit = uitype_bits[k]
  if bit then
    ancestors[bit] = true
  end
  for inh in pairs(uiobjectdata[k].inherits) do
    for b in pairs(computeAncestors(inh)) do
      ancestors[b] = true
    end
  end
  uitype_ancestors[k] = ancestors
  return ancestors
end
for k in pairs(uiobjectdata) do
  computeAncestors(k)
end
local uiobjectimpl = parseYaml('data/uiobjectimpl.yaml')
local uiobjectinits = {}
local function mkuiobjectinit(k)
  local init = uiobjectinits[k]
  if not init then
    init = {}
    local v = uiobjectdata[k]
    for inh in pairs(v.inherits) do
      Mixin(init, mkuiobjectinit(inh))
    end
    for fk, fv in pairs(v.fieldinitoverrides or {}) do
      init[fk] = valstr(fv)
    end
    for fk, fv in pairs(v.fields) do
      if fv.init ~= nil then
        init[fk] = valstr(fv.init)
      elseif fv.type == 'hlist' then
        init[fk] = 'gencode.hlist()'
      end
    end
    if k == 'EditBox' or k == 'MessageFrame' then -- TODO unhack
      init.fontObject = 'gencode.CreateUIObject(\'font\')'
    end
    uiobjectinits[k] = init
  end
  return init
end
local uiobjectimplimplmakers = {
  luafile = function(impl, k)
    local modules = {}
    for m in sorted(impl.modules or {}) do
      table.insert(modules, m)
    end
    for _, sql in ipairs(impl.sqls or {}) do
      ensuresql(sql)
    end
    local src = 'data/uiobjects/' .. k .. '.lua'
    return {
      delegate = true,
      impl = readFile(src),
      modules = modules,
      sqls = impl.sqls,
      src = '@./' .. src,
    }
  end,
  moduledelegate = function(impl, k)
    return {
      delegate = true,
      impl = ('return (...)[%q]'):format(k:sub(k:find('/') + 1)),
      modules = { impl.name },
    }
  end,
}
local uiobjectimplmakers = {
  none = function()
    return {
      impl = 'return function() end',
      modules = {},
    }
  end,
  getter = function(impl)
    local t = { 'return function(self)return ' }
    for i, f in ipairs(impl) do
      table.insert(t, (i == 1 and '' or ',') .. 'self.' .. f.name)
    end
    table.insert(t, ' end')
    return {
      impl = table.concat(t),
      modules = {},
    }
  end,
  setter = function(impl, mv)
    local t = { 'return function(self' }
    for _, f in ipairs(impl) do
      table.insert(t, ',')
      table.insert(t, f.name)
    end
    table.insert(t, ')')
    for i, f in ipairs(impl) do
      local spec = mv.inputs[i]
      table.insert(t, 'self.')
      table.insert(t, f.name)
      table.insert(t, '=')
      if spec and spec.default ~= nil then
        table.insert(t, f.name .. '~=nil and ' .. f.name .. ' or ' .. valstr(spec.default))
      else
        table.insert(t, f.name)
      end
      table.insert(t, ';')
    end
    table.insert(t, 'end')
    return {
      impl = table.concat(t),
      modules = {},
    }
  end,
  settexture = function(impl)
    local t = { 'local gencode=...;return function(self,tex)' }
    table.insert(t, 'local t=gencode.ToTexture(self,tex,self.')
    table.insert(t, impl.field)
    table.insert(t, ');if t then gencode.SetParent(t,self);if t:GetNumPoints()==0 then t:SetAllPoints()end t:SetShown(')
    table.insert(t, impl.shown or 'true')
    table.insert(t, ');')
    if impl.hidesreplaced then
      table.insert(t, ('local old=self.%s;if old and old~=t then old:Hide();'):format(impl.field))
      if impl.drawlayer then
        table.insert(t, 'old:SetDrawLayer(\'ARTWORK\');')
      end
      table.insert(t, 'end ')
    end
    if impl.drawlayer then
      table.insert(t, ('t:SetDrawLayer(%q);'):format(impl.drawlayer))
    end
    table.insert(t, 'end self.')
    table.insert(t, impl.field)
    table.insert(t, '=t;')
    if impl['return'] then
      table.insert(t, 'return true;')
    end
    table.insert(t, 'end')
    return {
      delegate = true,
      impl = table.concat(t),
      modules = { 'gencode' },
    }
  end,
  uiobjectimpl = function(impl)
    return dispatch(uiobjectimplimplmakers, uiobjectimpl[impl], impl)
  end,
}
local uimethodimpls = {}
for k, v in pairs(uiobjectdata) do
  local t = {}
  for mk, mv in pairs(v.methods) do
    t[mk] = { mv = mv, implimpl = dispatch(uiobjectimplmakers, mv.impl or 'none', mv, k) }
  end
  uimethodimpls[k] = t
end

local uiobjects = {}
for k, v in pairs(uiobjectdata) do
  local constructor = { 'local gencode=...;return function()return{' }
  for fk, fv in sorted(mkuiobjectinit(k)) do
    table.insert(constructor, ('%s=%s,'):format(fk, fv))
  end
  table.insert(constructor, '}end')
  local scripts = {}
  for sk in pairs(v.scripts or {}) do
    scripts[sk:lower()] = true
  end
  uiobjects[k] = {
    childField = v.childField,
    constructor = table.concat(constructor),
    inherits = v.inherits,
    objectType = v.objectType,
    scripts = scripts,
    singleton = v.singleton,
    uitype_bit = uitype_bits[k],
  }
end

local luaobjects = {}
local luaobjectdata = parseYaml('data/products/' .. product .. '/luaobjects.yaml')
do
  for k, v in pairs(luaobjectdata) do
    luaobjects[k] = {
      impl = v.impl,
      inherits = v.inherits,
      virtual = v.virtual,
    }
  end
end

local xmlraw = parseYaml('data/products/' .. product .. '/xml.yaml')
local xmlranks = require('tools.xmlorder').ranks(xmlraw)
local xmlimpls = (function()
  local tree = xmlraw
  local newtree = {}
  for k, v in pairs(tree) do
    local aimpls = {}
    local t = k
    while t do
      for n, a in pairs(tree[t].attributes or {}) do
        if a.impl then
          aimpls[n] = {
            impl = a.impl,
            name = n,
            rank = xmlranks[t .. '.' .. n] or xmlranks.rest,
          }
        end
      end
      t = tree[t].extends
    end
    local tag = v.impl
    if type(tag) == 'table' and tag.call and tag.call.argument == 'self' then
      local arg = v.extends
      while tree[arg].virtual do
        arg = tree[arg].extends
      end
      tag = Mixin({}, tag, { call = Mixin({}, tag.call, { argument = arg:lower() }) })
    end
    newtree[k:lower()] = {
      attrs = aimpls,
      rank = xmlranks[k] or xmlranks.rest,
      tag = tag,
    }
  end
  return newtree
end)()

local xmlflat = (function()
  local tree = xmlraw
  local newtree = {}
  for k, v in pairs(tree) do
    if not v.virtual then
      local attrs = {}
      local warnsinvalid = {}
      for ak, av in pairs(v.attributes or {}) do
        attrs[ak] = av.type
        if av.warnsoninvalid then
          warnsinvalid[ak] = true
        end
      end
      local t = v
      while t.extends do
        t = tree[t.extends]
        for ak, av in pairs(t.attributes or {}) do
          attrs[ak] = av.type
          if av.warnsoninvalid then
            warnsinvalid[ak] = true
          end
        end
      end
      -- children/supertypes climb the same extends chain (stopping
      -- supertypes-climbing at a sealed tag: extends is type inheritance,
      -- not substitution-group membership, and some tags share a type with
      -- a generic tag while only being legal in a narrower spot -- issue
      -- #778) via wowless/xmlutil.lua, the same shared implementation
      -- tools/xmlcontainment.lua's other build-time queries use directly,
      -- rather than a second, independently-maintained copy of it here.
      local kids, text = xmlutil.childrenOf(tree, k)
      local supertypes = xmlutil.supertypesOf(tree, k)
      assert(not v.sealed or v.extends, k .. ' is sealed but has no extends')
      assert(not text or #kids == 0, 'both text and kids on ' .. k)
      newtree[k:lower()] = {
        attributes = attrs,
        children = kids,
        containmentwarnings = v.containmentwarnings,
        root = v.root,
        supertypes = supertypes,
        text = text,
        warnsinvalid = warnsinvalid,
      }
    end
  end
  return newtree
end)()

local coutdefaults
coutdefaults = {
  any = function()
    return 1
  end,
  arrayof = function(inner)
    return { dispatch(coutdefaults, inner) }
  end,
  boolean = function()
    return false
  end,
  FileAsset = function()
    return 1
  end,
  enum = function(enumname)
    local meta = assert(globals.Enum[enumname .. 'Meta'], 'missing meta enum for ' .. enumname)
    return (assert(meta.MinValue, 'missing MinValue in meta for ' .. enumname))
  end,
  ['function'] = function()
    return nil
  end,
  ['nil'] = function()
    return nil
  end,
  number = function()
    return 1
  end,
  oneornil = function()
    return nil
  end,
  string = function()
    return ''
  end,
  stringenum = function(name)
    local least
    for k in pairs(stringenums[name]) do
      least = (least == nil or k < least) and k or least
    end
    return least
  end,
  structure = function(name)
    local st = assert(structures[name], name)
    local result = {}
    for fname, field in pairs(st.fields) do
      local fval
      if field.stub ~= nil then
        fval = field.stub
      elseif field.default ~= nil then
        fval = field.default
      elseif not field.nilable or field.stubnotnil then
        fval = dispatch(coutdefaults, field.type)
      end
      if fval ~= nil then
        result[fname] = fval
      end
    end
    return result
  end,
  luaobject = function(name)
    return name
  end,
  table = function()
    return {}
  end,
  uiobject = function(name)
    return name
  end,
  unit = function()
    return 'player'
  end,
  unknown = function()
    return nil
  end,
}

local structdefaults = {}
for name in pairs(structures) do
  structdefaults[name] = coutdefaults.structure(name)
end

local data = {
  build = parseYaml('data/products/' .. product .. '/build.yaml'),
  config = parseYaml('data/products/' .. product .. '/config.yaml'),
  cvars = parseYaml('data/products/' .. product .. '/cvars.yaml'),
  events = events,
  globals = globals,
  luaobjects = luaobjects,
  product = product,
  sqls = sqls,
  stringenums = stringenums,
  structdefaults = structdefaults,
  structures = structures,
  uiobjects = uiobjects,
  xmlflat = xmlflat,
  xmlimpls = xmlimpls,
  xmlranks = {
    last = math.max(unpack(require('pl.tablex').values(xmlranks))),
    scripts = xmlranks.scripts,
  },
}

local function cstring(s)
  return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t') .. '"'
end

local function simple_cinputtype(suffix)
  local fn = function(verb, nilable, idx)
    return string.format('wowless_%s%s%s(L, %s)', verb, nilable and 'nilable' or '', suffix, idx)
  end
  return function()
    return fn
  end
end
local cinputtypes

-- An arrayof check takes its element check as a function pointer, so the element
-- check must be callable as fn(L, idx) with no extra arguments.
local function arrayof_check_name(inner)
  local call = dispatch(cinputtypes, inner)('stubcheck', false, 0)
  return assert(call:match('^([%w_]+)%(L, 0%)$'), 'unsupported arrayof element check: ' .. call)
end

cinputtypes = {
  any = simple_cinputtype('any'),
  arrayof = function(inner)
    local check_name = arrayof_check_name(inner)
    return function(verb, nilable, idx)
      local effective_verb = verb == 'implcheck' and 'stubcheck' or verb
      return string.format(
        'wowless_%s%sarrayof(L, %s, %s)',
        effective_verb,
        nilable and 'nilable' or '',
        idx,
        check_name
      )
    end
  end,
  boolean = simple_cinputtype('boolean'),
  enum = simple_cinputtype('enum'),
  FileAsset = simple_cinputtype('fileasset'),
  finitenumber = simple_cinputtype('finitenumber'),
  TextureAsset = simple_cinputtype('textureasset'),
  ['function'] = simple_cinputtype('function'),
  gender = simple_cinputtype('gender'),
  int32 = simple_cinputtype('int32'),
  ['nil'] = simple_cinputtype('nil'),
  luaobject = function(name)
    return function(verb, nilable, idx)
      local ns = nilable and 'nilable' or ''
      return string.format('wowless_%s%sluaobject_%s(L, %s)', verb, ns, safename(name), idx)
    end
  end,
  number = simple_cinputtype('number'),
  nominalfinitenumber = simple_cinputtype('nominalfinitenumber'),
  strictnumber = simple_cinputtype('strictnumber'),
  string = simple_cinputtype('string'),
  stringenum = function(name)
    local n = 0
    for _ in pairs(stringenums[name]) do
      n = n + 1
    end
    return function(verb, nilable, idx)
      return string.format(
        'wowless_%s%sstringenum(L, %s, wowless_stringenum_%s_values, %d)',
        verb,
        nilable and 'nilable' or '',
        idx,
        safename(name),
        n
      )
    end
  end,
  structure = function(name)
    assert(structures[name], name)
    return function(_, nilable, idx)
      return string.format('wowless_stubcheck%sstruct_%s(L, %s)', nilable and 'nilable' or '', safename(name), idx)
    end
  end,
  table = simple_cinputtype('table'),
  uiAddon = simple_cinputtype('uiaddon'),
  uiobject = function(name)
    return function(verb, nilable, idx)
      return string.format('wowless_%s%suiobject_%s(L, %s)', verb, nilable and 'nilable' or '', safename(name), idx)
    end
  end,
  unit = simple_cinputtype('unit'),
  unknown = simple_cinputtype('unknown'),
}

local function simple_coutputtype(suffix)
  return function(nilable, idx)
    return string.format('wowless_imploutput%s%s(L, %s)', nilable and 'nilable' or '', suffix, idx)
  end
end

local coutputtypes
coutputtypes = {
  any = simple_coutputtype('any'),
  arrayof = function(inner, nilable, idx)
    local check_name = arrayof_check_name(inner)
    return string.format('wowless_stubcheck%sarrayof(L, %s, %s)', nilable and 'nilable' or '', idx, check_name)
  end,
  boolean = simple_coutputtype('boolean'),
  enum = function(_, nilable, idx)
    return (simple_coutputtype('enum'))(nilable, idx)
  end,
  FileAsset = simple_coutputtype('fileasset'),
  ['function'] = simple_coutputtype('function'),
  luaobject = function(typename, nilable, idx)
    local ns = nilable and 'nilable' or ''
    return string.format('wowless_imploutput%sluaobject_%s(L, %s)', ns, safename(typename), idx)
  end,
  ['nil'] = simple_coutputtype('nil'),
  number = simple_coutputtype('number'),
  oneornil = simple_coutputtype('oneornil'),
  string = simple_coutputtype('string'),
  stringenum = function(name, nilable, idx)
    local n = 0
    for _ in pairs(stringenums[name]) do
      n = n + 1
    end
    local ns = nilable and 'nilable' or ''
    return string.format(
      'wowless_imploutput%sstringenum(L, %s, wowless_stringenum_%s_values, %d)',
      ns,
      idx,
      safename(name),
      n
    )
  end,
  structure = function(name, nilable, idx)
    return string.format('wowless_stubcheck%sstruct_%s(L, %s)', nilable and 'nilable' or '', safename(name), idx)
  end,
  table = simple_coutputtype('table'),
  uiobject = function(typename, nilable, idx)
    local ns = nilable and 'nilable' or ''
    return string.format('wowless_imploutput%suiobject(L, %s, %d)', ns, idx, assert(uitype_bits[typename], typename))
  end,
  unit = simple_coutputtype('unit'),
  unknown = simple_coutputtype('unknown'),
}

local lines = {}
local function emit(fmt, ...)
  table.insert(lines, string.format(fmt, ...))
end

emit('#include "wowless/typecheck.h"')
emit('')

-- Assign integer typeids to all luaobject types (sorted for determinism)
local luaobject_typeids = {}
do
  local i = 0
  for loname in sorted(luaobjectdata) do
    luaobject_typeids[loname] = i
    i = i + 1
  end
end

-- Flatten luaobject methods per type (resolve inheritance), tracking source type.
local luaobject_flat = {} -- [loname][mname] = method_config
local luaobject_source = {} -- [loname][mname] = source_typename
local function lo_flatten(k)
  if luaobject_flat[k] then
    return luaobject_flat[k]
  end
  local v = luaobjectdata[k]
  local flat = {}
  local src = {}
  if v.inherits then
    lo_flatten(v.inherits)
    for mk, me in pairs(luaobject_flat[v.inherits]) do
      flat[mk] = me
      src[mk] = luaobject_source[v.inherits][mk]
    end
  end
  for mk, mv in pairs(v.methods or {}) do
    flat[mk] = mv
    src[mk] = k
  end
  luaobject_flat[k] = flat
  luaobject_source[k] = src
  return flat
end
for loname in pairs(luaobjectdata) do
  lo_flatten(loname)
end

local function push_scalar(val)
  local t = type(val)
  if t == 'boolean' then
    return string.format('lua_pushboolean(L, %d)', val and 1 or 0)
  elseif t == 'number' then
    return string.format('lua_pushnumber(L, %g)', val)
  elseif t == 'string' then
    return string.format('lua_pushliteral(L, %s)', cstring(val))
  else
    error('unsupported push type: ' .. t)
  end
end

local emit_expr
emit_expr = function(val)
  if type(val) == 'table' then
    local n = 0
    for _ in pairs(val) do
      n = n + 1
    end
    emit('  lua_createtable(L, 0, %d);', n)
    for vk, vv in pairs(val) do
      emit_expr(vk)
      emit_expr(vv)
      emit('  lua_rawset(L, -3);')
    end
  else
    emit('  %s;', push_scalar(val))
  end
end

local coutpushers
coutpushers = {
  arrayof = function(inner, val)
    emit('  lua_createtable(L, %d, 0);', #val)
    for i, elem in ipairs(val) do
      dispatch(coutpushers, inner, elem)
      emit('  lua_rawseti(L, -2, %d);', i)
    end
  end,
  any = emit_expr,
  boolean = emit_expr,
  enum = function(_, val)
    emit_expr(val)
  end,
  FileAsset = emit_expr,
  number = emit_expr,
  string = emit_expr,
  stringenum = emit_expr,
  structure = function(name, val)
    local st = assert(structures[name], name)
    local n = 0
    for _ in pairs(val) do
      n = n + 1
    end
    emit('  lua_createtable(L, 0, %d);', n)
    for fname, fval in pairs(val) do
      emit_expr(fname)
      dispatch(coutpushers, st.fields[fname].type, fval)
      emit('  lua_rawset(L, -3);')
    end
    if st.mixin then
      emit('  wowless_applymixin(L, %s);', cstring(st.mixin))
    end
  end,
  luaobject = function(name, _)
    emit('  wowless_stubcreateluaobject(L, %s);', cstring(name))
  end,
  table = emit_expr,
  uiobject = function(name, _)
    emit('  wowless_stubcreateuiobject(L, %s);', cstring(name))
  end,
}

for sname in sorted(structures) do
  emit('static void wowless_stubcheckstruct_%s(lua_State *L, int idx);', safename(sname))
  emit('static void wowless_stubchecknilablestruct_%s(lua_State *L, int idx);', safename(sname))
end
if next(structures) then
  emit('')
end
for sename, sevalues in sorted(stringenums) do
  local values = {}
  for k in pairs(sevalues) do
    values[#values + 1] = k
  end
  table.sort(values)
  local entries = {}
  for _, v in ipairs(values) do
    entries[#entries + 1] = cstring(v)
  end
  emit(
    'static const char * const wowless_stringenum_%s_values[] = {%s};',
    safename(sename),
    table.concat(entries, ', ')
  )
end
if next(stringenums) then
  emit('')
end
for uname in sorted(uiobjectdata) do
  emit('static bool wowless_isuiobject_%s(lua_State *L, int idx);', safename(uname))
  emit('static bool wowless_isnilableuiobject_%s(lua_State *L, int idx);', safename(uname))
  emit('static void wowless_stubcheckuiobject_%s(lua_State *L, int idx);', safename(uname))
  emit('static void wowless_stubchecknilableuiobject_%s(lua_State *L, int idx);', safename(uname))
  emit('static void wowless_implcheckuiobject_%s(lua_State *L, int idx);', safename(uname))
  emit('static void wowless_implchecknilableuiobject_%s(lua_State *L, int idx);', safename(uname))
end
emit('')
for loname in sorted(luaobjectdata) do
  emit('static bool wowless_isluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static bool wowless_isnilableluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_stubcheckluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_stubchecknilableluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_implcheckluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_implchecknilableluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_imploutputluaobject_%s(lua_State *L, int idx);', safename(loname))
  emit('static void wowless_imploutputnilableluaobject_%s(lua_State *L, int idx);', safename(loname))
end
emit('')

for sname, st in sorted(structures) do
  emit('static void wowless_stubcheckstruct_%s(lua_State *L, int idx) {', safename(sname))
  emit('  idx = lua_absindex(L, idx);')
  emit('  wowless_stubchecktable(L, idx);')
  for fname, field in sorted(st.fields) do
    local field_nilable = field.nilable or field.default ~= nil
    local ftype = field.type
    emit('  lua_pushliteral(L, %s);', cstring(fname))
    emit('  lua_rawget(L, idx);')
    emit('  %s;', dispatch(cinputtypes, ftype)('stubcheck', field_nilable, -1))
    emit('  lua_pop(L, 1);')
  end
  emit('}')
  emit('')
  emit('static void wowless_stubchecknilablestruct_%s(lua_State *L, int idx) {', safename(sname))
  emit('  if (!lua_isnoneornil(L, idx)) {')
  emit('    wowless_stubcheckstruct_%s(L, idx);', safename(sname))
  emit('  }')
  emit('}')
  emit('')
end

for uname in sorted(uiobjectdata) do
  emit('static bool wowless_isuiobject_%s(lua_State *L, int idx) {', safename(uname))
  emit('  return wowless_isuiobject(L, idx, %d);', uitype_bits[uname])
  emit('}')
  emit('')
  emit('static bool wowless_isnilableuiobject_%s(lua_State *L, int idx) {', safename(uname))
  emit('  return wowless_isnilableuiobject(L, idx, %d);', uitype_bits[uname])
  emit('}')
  emit('')
  emit('static void wowless_stubcheckuiobject_%s(lua_State *L, int idx) {', safename(uname))
  emit('  if (!wowless_isuiobject_%s(L, idx)) luaL_typerror(L, idx, "uiobject");', safename(uname))
  emit('}')
  emit('')
  emit('static void wowless_stubchecknilableuiobject_%s(lua_State *L, int idx) {', safename(uname))
  emit('  if (!wowless_isnilableuiobject_%s(L, idx)) luaL_typerror(L, idx, "uiobject");', safename(uname))
  emit('}')
  emit('')
  emit('static void wowless_implcheckuiobject_%s(lua_State *L, int idx) {', safename(uname))
  if uname == 'Font' then
    emit('  if (lua_type(L, idx) == LUA_TSTRING) {')
    emit('    lua_getglobal(L, lua_tostring(L, idx));')
    emit('    lua_replace(L, idx);')
    emit('  }')
  end
  emit('  wowless_implcheckuiobject(L, idx, %d);', uitype_bits[uname])
  emit('}')
  emit('')
  emit('static void wowless_implchecknilableuiobject_%s(lua_State *L, int idx) {', safename(uname))
  if uname == 'Font' then
    emit('  if (!lua_isnoneornil(L, idx)) {')
    emit('    wowless_implcheckuiobject_%s(L, idx);', safename(uname))
    emit('  }')
  else
    emit('  wowless_implchecknilableuiobject(L, idx, %d);', uitype_bits[uname])
  end
  emit('}')
  emit('')
end

for loname in sorted(luaobjectdata) do
  local tid = luaobject_typeids[loname]
  emit('static bool wowless_isluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  return wowless_isluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
  emit('static bool wowless_isnilableluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  return wowless_isnilableluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
  emit('static void wowless_stubcheckluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_stubcheckluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
  emit('static void wowless_stubchecknilableluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_stubchecknilableluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
  emit('static void wowless_implcheckluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_implcheckluaobject(L, idx, %d, %s);', tid, cstring(loname))
  emit('}')
  emit('')
  emit('static void wowless_implchecknilableluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_implchecknilableluaobject(L, idx, %d, %s);', tid, cstring(loname))
  emit('}')
  emit('')
  emit('static void wowless_imploutputluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_imploutputluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
  emit('static void wowless_imploutputnilableluaobject_%s(lua_State *L, int idx) {', safename(loname))
  emit('  wowless_imploutputnilableluaobject(L, idx, %d);', tid)
  emit('}')
  emit('')
end

emit('static const struct wowless_uitype wowless_uitypes_by_bit[] = {')
for uname in sorted(uiobjectdata) do
  local bits = uitype_ancestors[uname]
  local terms = {}
  for b in pairs(bits) do
    terms[#terms + 1] = b
  end
  table.sort(terms)
  if #terms > 0 then
    local parts = {}
    for _, b in ipairs(terms) do
      parts[#parts + 1] = 'UINT64_C(1) << ' .. b
    end
    emit('  {%s}, /* %s */', table.concat(parts, ' | '), uname)
  else
    emit('  {0}, /* %s */', uname)
  end
end
emit('};')
emit('')
emit('static int wowless_uiobject_new(lua_State *L) {')
emit('  int id = luaL_checkinteger(L, 1);')
emit('  int bit = luaL_checkinteger(L, 2);')
emit('  struct wowless_uiobject_data *ud =')
emit('      (struct wowless_uiobject_data *)lua_newuserdata(L, sizeof(struct wowless_uiobject_data));')
emit('  ud->marker = &wowless_uiobject_marker;')
emit('  ud->id = id;')
emit('  ud->uitype = &wowless_uitypes_by_bit[bit];')
emit('  return 1;')
emit('}')
emit('')

local function emit_stub_outputs(outs)
  for _, out in ipairs(outs) do
    local val
    if out.stub ~= nil then
      val = out.stub
    elseif out.default ~= nil then
      val = out.default
    elseif not out.nilable or out.stubnotnil then
      val = dispatch(coutdefaults, out.type)
    end
    if val == nil then
      emit('  lua_pushnil(L);')
    else
      dispatch(coutpushers, out.type, val)
    end
  end
end

-- Luaobject method C stubs, generated per SOURCE TYPE (not per concrete type).
-- Virtual type stubs skip the self-check since virtual types can't be instantiated;
-- their stubs are shared across all concrete subtypes that inherit the method.
for loname in sorted(luaobjectdata) do
  local lodata = luaobjectdata[loname]
  if not lodata.impl then
    for mname, mv in sorted(lodata.methods or {}) do
      local inputs = mv.inputs or {}
      local outputs = mv.outputs or {}
      emit('static int stub_lomethod_%s_%s(lua_State *L) {', safename(loname), safename(mname))
      if not lodata.virtual then
        emit('  wowless_stubcheckluaobject_%s(L, 1);', safename(loname))
      end
      for i, inp in ipairs(inputs) do
        local nilable = inp.nilable or inp.default ~= nil
        emit('  %s', dispatch(cinputtypes, inp.type)('stubcheck', nilable, i + 1) .. ';')
      end
      if mv.inputs ~= nil then
        emit('  wowless_stubcheckextraargs(L, %d, %s);', #inputs + 1, cstring(loname .. ':' .. mname))
      end
      emit_stub_outputs(outputs)
      emit('  return %d;', #outputs)
      emit('}')
      emit('')
    end
  end
end

-- Luaobject method C implstubs (impl types like LuaFunctionContainer)
for loname in sorted(luaobjectdata) do
  local lodata = luaobjectdata[loname]
  if not lodata.virtual and lodata.impl then
    for mname in sorted(lodata.methods or {}) do
      emit('static int implstub_lomethod_%s_%s(lua_State *L) {', safename(loname), safename(mname))
      emit('  wowless_implcheckluaobject_%s(L, 1);', safename(loname))
      emit('  return wowless_impl_stub(L);') -- TODO: check inputs and outputs -- issue #667
      emit('}')
      emit('')
    end
  end
end

local function emit_stub_body(key, cfg, inputcheck)
  local allinps = cfg.inputs or {}
  local instride = cfg.instride or 0
  local nsins = #allinps - instride
  for i = 1, nsins do
    emit('  %s', inputcheck(allinps[i], i))
  end
  if instride > 0 then
    emit('  int i, n = lua_gettop(L);')
    emit('  for (i = %d; i <= n; i += %d) {', nsins + 1, instride)
    for j = nsins + 1, #allinps do
      emit('    %s', inputcheck(allinps[j], 'i + ' .. (j - nsins - 1)))
    end
    emit('  }')
  end
  if cfg.inputs ~= nil and instride == 0 then
    emit('  wowless_stubcheckextraargs(L, %d, %s);', nsins, cstring(key))
  end
  local allouts = not cfg.stubnothing and cfg.outputs or {}
  local outstride = cfg.outstride or 0
  local nonstride = #allouts - outstride
  local outs
  if cfg.stuboutstrides ~= nil then
    outs = {}
    for i = 1, nonstride do
      table.insert(outs, allouts[i])
    end
    for _ = 1, cfg.stuboutstrides do
      for j = nonstride + 1, #allouts do
        table.insert(outs, allouts[j])
      end
    end
  else
    outs = allouts
  end
  emit_stub_outputs(outs)
  emit('  return %d;', #outs)
end

local function cpermissive(inp, idx)
  local is_check = dispatch(cinputtypes, inp.type)('is', false, idx)
  return ('if (!lua_isnoneornil(L, %d) && !%s) { %s; lua_replace(L, %d); }'):format(
    idx,
    is_check,
    push_scalar(inp.default),
    idx
  )
end

local function stub_inputcheck(inp, idx)
  if inp.permissive then
    return cpermissive(inp, idx)
  end
  local nilable = inp.nilable or inp.default ~= nil
  return dispatch(cinputtypes, inp.type)('stubcheck', nilable, idx) .. ';'
end

-- Output names in a generated usage string are never bracketed. Kept in
-- sync with tools/gentest.lua's own outnames().
local function outnames(list, stride)
  assert(not stride or stride == 0, 'outnames: stride not supported')
  local t = {}
  for _, item in ipairs(list or {}) do
    table.insert(t, item.name)
  end
  return table.concat(t, ', ')
end

-- Joins names for a Usage: string, bracketing a trailing run of nilable
-- args (e.g. "table [, value]") to match the real client's convention.
-- Requires the list to be shaped exactly [non-nilables..., nilables...]
-- (hard errors on interleaving) and rejects a strided (variadic) list,
-- since bracket notation doesn't apply to either.
local function names(list, stride)
  assert(not stride or stride == 0, 'names: stride not supported')
  list = list or {}
  local function isnilable(item)
    return item.nilable or item.default ~= nil
  end
  local n = #list
  local seennilable = false
  for i = 1, n do
    if isnilable(list[i]) then
      seennilable = true
    else
      assert(not seennilable, 'names: non-nilable arg after nilable arg')
    end
  end
  local split = n + 1
  for i = 1, n do
    if isnilable(list[i]) then
      split = i
      break
    end
  end
  local required = {}
  for i = 1, split - 1 do
    table.insert(required, list[i].name)
  end
  local result = table.concat(required, ', ')
  for i = split, n do
    local sep
    if i == split then
      sep = result ~= '' and ' [, ' or '['
    else
      sep = '[, '
    end
    result = result .. sep .. list[i].name
  end
  if split <= n then
    result = result .. string.rep(']', n - split + 1)
  end
  return result
end

-- Text the client puts before "Usage: ..." when a non-nil argument of these
-- types fails its check. Kept in sync with tools/gentest.lua's own copy.
local genusagedetails = {
  finitenumber = 'must be a finite number',
  int32 = 'outside of expected range -2147483648 to 2147483647',
  nominalfinitenumber = 'must be a finite number',
}

-- Emits the argument checks of a genusage API: an argument that fails its
-- type check raises "bad argument #N to '?' (Usage: ...)", with the usage
-- string generated from the API's signature.
local function emit_genusagechecks(name, v, inputs)
  local instride = v.instride or 0
  local nsins = #inputs - instride
  local usage = ('Usage: local %s = %s(%s)'):format(outnames(v.outputs, v.outstride), name, names(v.inputs, v.instride))
  local function check(inp, idx)
    local nilable = inp.nilable or inp.default ~= nil
    if inp.type == 'any' and nilable then
      return nil -- Every value passes.
    end
    local is = dispatch(cinputtypes, inp.type)('is', nilable, idx)
    local detail = genusagedetails[inp.type]
    if detail then
      return ('if (!%s) luaL_argerror(L, %s, lua_isnoneornil(L, %s) ? usage : %s);'):format(
        is,
        idx,
        idx,
        cstring(detail .. ' - ' .. usage)
      )
    end
    return ('if (!%s) luaL_argerror(L, %s, usage);'):format(is, idx)
  end
  emit('  const char *usage = %s;', cstring(usage))
  for i = 1, nsins do
    local c = check(inputs[i], i)
    if c then
      emit('  %s', c)
    end
  end
  if instride > 0 then
    emit('  int i, n = lua_gettop(L);')
    emit('  for (i = %d; i <= n; i += %d) {', nsins + 1, instride)
    for j = nsins + 1, #inputs do
      local c = check(inputs[j], 'i + ' .. (j - nsins - 1))
      if c then
        emit('    %s', c)
      end
    end
    emit('  }')
  end
end

local function emit_implstub_body(name, v, fn, extra_first_input)
  local check_inputs = v.inputs ~= nil or extra_first_input ~= nil
  local check_outputs = v.outputs ~= nil
  local inputs = v.inputs or {}
  if extra_first_input ~= nil then
    inputs = { extra_first_input }
    for _, inp in ipairs(v.inputs or {}) do
      table.insert(inputs, inp)
    end
  end
  local outputs = v.outputs or {}
  local outstride = v.outstride or 0
  local instride = v.instride or 0
  local nfixed = #outputs - outstride
  local nsins = #inputs - instride
  if check_inputs then
    local function check(inp, idx)
      if inp.permissive then
        return cpermissive(inp, idx)
      end
      local nilable = inp.nilable or inp.default ~= nil
      return dispatch(cinputtypes, inp.type)('implcheck', nilable, idx) .. ';'
    end
    local function usagecheck(inp, idx)
      local nilable = inp.nilable or inp.default ~= nil
      return ('if (!%s) return luaL_error(L, %s);'):format(
        dispatch(cinputtypes, inp.type)('is', nilable, idx),
        cstring('Usage: ' .. v.usage)
      )
    end
    if v.genusage then
      emit_genusagechecks(name, v, inputs)
    else
      local inputcheck = v.usage and usagecheck or check
      for i = 1, nsins do
        emit('  %s', inputcheck(inputs[i], i))
      end
      if instride > 0 then
        emit('  int i, n = lua_gettop(L);')
        emit('  for (i = %d; i <= n; i += %d) {', nsins + 1, instride)
        for j = nsins + 1, #inputs do
          emit('    %s', inputcheck(inputs[j], 'i + ' .. (j - nsins - 1)))
        end
        emit('  }')
      end
      if v.usage then
        for i = 1, nsins do
          emit('  %s', check(inputs[i], i))
        end
        if instride > 0 then
          emit('  for (i = %d; i <= n; i += %d) {', nsins + 1, instride)
          for j = nsins + 1, #inputs do
            emit('    %s', check(inputs[j], 'i + ' .. (j - nsins - 1)))
          end
          emit('  }')
        end
      end
    end
    if instride == 0 and not v.manualinputs then
      emit('  wowless_stubcheckextraargs(L, %d, %s);', nsins, cstring(name))
    end
  end
  for i = 1, nsins do
    local inp = inputs[i]
    if inp.default ~= nil then
      emit('  if (lua_isnoneornil(L, %d)) {', i)
      emit('    if (lua_gettop(L) < %d) lua_settop(L, %d);', i, i)
      emit('    %s;', push_scalar(inp.default))
      emit('    lua_replace(L, %d);', i)
      emit('  }')
    end
  end
  if check_outputs then
    emit('  int ret = %s(L);', fn)
    if v.mayreturnnothing then
      emit('  if (ret == 0) return 0;')
    end
    if outstride == 0 then
      emit('  wowless_stubchecknreturns(L, ret, %d, %s);', #outputs, cstring(name))
      for i, out in ipairs(outputs) do
        local nilable = out.nilable
        local otype = out.type
        if out.default ~= nil then
          emit('  if (lua_isnil(L, %d)) {', i)
          emit('    %s;', push_scalar(out.default))
          emit('    lua_replace(L, %d);', i)
          emit('  } else {')
          emit('    %s;', dispatch(coutputtypes, otype, false, i))
          emit('  }')
        else
          emit('  %s;', dispatch(coutputtypes, otype, nilable, i))
        end
      end
    else
      if outstride > 1 then
        emit('  if (ret < %d || (ret - %d) %% %d != 0) {', nfixed, nfixed, outstride)
        emit('    return luaL_error(L, "wrong number of return values from %%s", %s);', cstring(name))
        emit('  }')
      end
      for i = 1, nfixed do
        emit('  %s;', dispatch(coutputtypes, outputs[i].type, outputs[i].nilable, i))
      end
      if outstride > 0 then
        emit('  for (int i = %d; i < ret; i += %d) {', nfixed, outstride)
        for j = 1, outstride do
          local out = outputs[nfixed + j]
          emit('    %s;', dispatch(coutputtypes, out.type, out.nilable, string.format('i + %d', j)))
        end
        emit('  }')
      end
    end
    emit('  return ret;')
  else
    emit('  return %s(L);', fn)
  end
end

-- UIObject method C stubs
local uiobjectcimplmakers = {
  getter = function(impl, mv, k, key)
    emit('  wowless_implcheckuiobject_%s(L, 1);', safename(k))
    emit('  wowless_stubcheckextraargs(L, 1, %s);', cstring(key))
    for i, f in ipairs(impl) do
      emit('  lua_getfield(L, 1, %s);', cstring(f.name))
      if mv.outputs[i].type.uiobject then
        emit('  if (!lua_isnil(L, -1)) {')
        emit('    lua_getfield(L, -1, "luarep");')
        emit('    lua_replace(L, -2);')
        emit('  }')
      end
    end
    emit('  return %d;', #impl)
  end,
  none = function(mv, k, key)
    if mv.inputs ~= nil then
      local inputs_with_self = { { type = { uiobject = k } } }
      for _, inp in ipairs(mv.inputs) do
        table.insert(inputs_with_self, inp)
      end
      emit_stub_body(key, Mixin({}, mv, { inputs = inputs_with_self }), stub_inputcheck)
    else
      emit('  wowless_stubcheckuiobject_%s(L, 1);', safename(k))
      emit_stub_body(key, mv, stub_inputcheck)
    end
  end,
  setter = function(impl, mv, k, key)
    emit('  wowless_implcheckuiobject_%s(L, 1);', safename(k))
    for i, inp in ipairs(mv.inputs) do
      local nilable = inp.nilable or inp.default ~= nil
      emit('  %s;', dispatch(cinputtypes, inp.type)('implcheck', nilable, i + 1))
    end
    emit('  wowless_stubcheckextraargs(L, %d, %s);', #impl + 1, cstring(key))
    for i, f in ipairs(impl) do
      local spec = mv.inputs[i]
      if spec.default ~= nil then
        emit('  if (lua_isnoneornil(L, %d)) {', i + 1)
        emit('    %s;', push_scalar(spec.default))
        emit('  } else {')
        emit('    lua_pushvalue(L, %d);', i + 1)
        emit('  }')
      else
        emit('  lua_pushvalue(L, %d);', i + 1)
      end
      emit('  lua_setvaluetaint(L, -1, NULL);')
      emit('  lua_setfield(L, 1, %s);', cstring(f.name))
    end
    emit('  return 0;')
  end,
}
for k, t in sorted(uimethodimpls) do
  for mk, e in sorted(t) do
    local key = k .. ':' .. mk
    local mv, implimpl = e.mv, e.implimpl
    local sn = safename(k) .. '_' .. safename(mk)
    local pending = (uiobjectdata[k].pendingerrors or {})[mk]
    local fname = (pending == 'ignored' and 'uiobject_method_' or 'uiobject_methodbody_') .. sn
    emit('static int %s(lua_State *L) {', fname)
    if mv.secureonly then
      emit('  if (wowless_forbidden(L)) return 0;')
    end
    if implimpl.delegate then
      local fn = implimpl.nobubblewrap and 'wowless_impl_stub_nobubblewrap' or 'wowless_impl_stub'
      emit_implstub_body(key, mv, fn, { type = { uiobject = k } })
    else
      dispatch(uiobjectcimplmakers, mv.impl or 'none', mv, k, key)
    end
    emit('}')
    emit('')
    if pending ~= 'ignored' then
      emit('static int uiobject_method_%s(lua_State *L) {', sn)
      emit('  return wowless_call_method(L, %s, %s);', fname, pending == 'unprefixed' and 'NULL' or cstring(mk))
      emit('}')
      emit('')
    end
  end
end

local ns_entries = {}
local global_entries = {}
for k, v in pairs(parseYaml('data/products/' .. product .. '/apis.yaml')) do
  local impl = v.impl and ensureimpl(v.impl)
  -- A nowrap impl is installed as is, unless it has genusage checks to run.
  local genusageonly = impl and impl.nowrap and v.genusage
  if not impl or not impl.nowrap or genusageonly then
    emit('static int api_%s(lua_State *L) {', safename(k))
    if v.protected then
      emit('  if (wowless_forbidden(L)) return 0;')
    end
    if v.unsupported then
      emit('  return luaL_error(L, "Script_%s: API unsupported in this version of World of Warcraft.");', k)
    elseif not v.impl then
      local inputcheck
      if v.usage then
        inputcheck = function(inp, idx)
          local nilable = inp.nilable or inp.default ~= nil
          return ('if (!%s) return luaL_error(L, %s);'):format(
            dispatch(cinputtypes, inp.type)('is', nilable, idx),
            cstring('Usage: ' .. v.usage)
          )
        end
      else
        inputcheck = stub_inputcheck
      end
      emit_stub_body(k, v, inputcheck)
    elseif genusageonly then
      emit_genusagechecks(k, v, v.inputs or {})
      emit('  return wowless_stdlib_stub(L);')
    else
      local fn = impl.nobubblewrap and 'wowless_impl_stub_nobubblewrap' or 'wowless_impl_stub'
      emit_implstub_body(k, v, fn)
    end
    emit('}')
    emit('')
  end
  local e = {
    genusageonly = genusageonly,
    impldata = impl,
    chunkname = impl and impl.src or k,
    secureonly = v.secureonly,
    sn = safename(k),
  }
  local dot = k:find('%.')
  if dot then
    local ns = k:sub(1, dot - 1)
    local shortname = k:sub(dot + 1)
    if not ns_entries[ns] then
      ns_entries[ns] = {}
    end
    ns_entries[ns][shortname] = e
  else
    global_entries[k] = e
  end
end

local function emit_stub_entry_statics(sn, entry)
  if entry.impldata then
    local impldata = entry.impldata
    local mods = impldata.modules or {}
    local sqls_list = impldata.sqls or {}
    if #mods > 0 then
      local parts = {}
      for _, m in ipairs(mods) do
        table.insert(parts, cstring(m))
      end
      emit('static const char *const implmods_%s[] = {%s, NULL};', sn, table.concat(parts, ', '))
    end
    if #sqls_list > 0 then
      local parts = {}
      for _, s in ipairs(sqls_list) do
        table.insert(parts, cstring(s))
      end
      emit('static const char *const implsqls_%s[] = {%s, NULL};', sn, table.concat(parts, ', '))
    end
    emit(
      'static const struct wowless_impl_data impldata_%s = {%s, %d, %s, %s, %s};',
      sn,
      cstring(impldata.impl),
      #impldata.impl,
      cstring(entry.chunkname),
      #mods > 0 and ('implmods_' .. sn) or 'NULL',
      #sqls_list > 0 and ('implsqls_' .. sn) or 'NULL'
    )
  end
end

local function emit_stub_entry(indent, name, entry)
  local d = entry.impldata
  emit(
    '%s{%s, %s, %d, %s},',
    indent,
    cstring(name),
    d and d.nowrap and not entry.genusageonly and 'NULL' or ('api_' .. entry.sn),
    entry.secureonly and 1 or 0,
    d and ('&impldata_' .. entry.sn) or 'NULL'
  )
end

for _, entry in sorted(global_entries) do
  emit_stub_entry_statics(entry.sn, entry)
end
for ns in sorted(ns_entries) do
  for _, entry in sorted(ns_entries[ns]) do
    emit_stub_entry_statics(entry.sn, entry)
  end
end
if next(global_entries) or next(ns_entries) then
  emit('')
end

emit('static const struct wowless_stub_entry stubs_global[] = {')
for name, entry in sorted(global_entries) do
  emit_stub_entry('  ', name, entry)
end
emit('  {NULL, NULL, 0, NULL}')
emit('};')
emit('')

for ns in sorted(ns_entries) do
  emit('static const struct wowless_stub_entry stubs_ns_%s[] = {', safename(ns))
  for name, entry in sorted(ns_entries[ns]) do
    emit_stub_entry('  ', name, entry)
  end
  emit('  {NULL, NULL, 0, NULL}')
  emit('};')
  emit('')
end

emit('static const struct wowless_ns_entry stubs_ns[] = {')
for ns in sorted(ns_entries) do
  emit('  {%s, stubs_ns_%s},', cstring(ns), safename(ns))
end
emit('  {NULL, NULL}')
emit('};')
emit('')

emit('static const struct wowless_stubs_spec stubs_spec = {')
emit('  stubs_global,')
emit('  stubs_ns,')
emit('};')
emit('')
-- Luaobject method impldata statics for impl types
for loname in sorted(luaobjectdata) do
  local lodata = luaobjectdata[loname]
  if not lodata.virtual and lodata.impl then
    for mname in sorted(lodata.methods or {}) do
      local sn = string.format('lomethod_%s_%s', safename(loname), safename(mname))
      local impl_src = string.format('return (...).methods[%q]', mname)
      emit('static const char *const implmods_%s[] = {%s, NULL};', sn, cstring(lodata.impl))
      emit(
        'static const struct wowless_impl_data impldata_%s = {%s, %d, %s, implmods_%s, NULL};',
        sn,
        cstring(impl_src),
        #impl_src,
        cstring(loname .. ':' .. mname),
        sn
      )
    end
  end
end
emit('')

-- Per-type luaobject method entry arrays; all (including inherited) methods are
-- pre-flattened at prep time via luaobject_flat, referencing the source type's stub.
-- wowless_load_luaobject_stubs deduplicates closures by C function pointer so that
-- inherited methods remain the same Lua function object across sibling types.
for loname in sorted(luaobjectdata) do
  emit('static const struct wowless_stub_entry lo_methods_%s[] = {', safename(loname))
  for mname in sorted(luaobject_flat[loname] or {}) do
    local source = luaobject_source[loname][mname]
    local source_data = luaobjectdata[source]
    local sn = string.format('lomethod_%s_%s', safename(source), safename(mname))
    if not source_data.virtual and source_data.impl then
      emit('  {%s, implstub_%s, 0, &impldata_%s},', cstring(mname), sn, sn)
    else
      emit('  {%s, stub_%s, 0, NULL},', cstring(mname), sn)
    end
  end
  emit('  {NULL, NULL, 0, NULL}')
  emit('};')
  emit('')
end

-- Luaobject type registry (all types including virtual).
emit('static const struct wowless_luaobject_type_entry lo_types[] = {')
for loname in sorted(luaobjectdata) do
  emit('  {%s, %d, lo_methods_%s},', cstring(loname), luaobject_typeids[loname], safename(loname))
end
emit('  {NULL, 0, NULL}')
emit('};')
emit('')

for k, t in sorted(uimethodimpls) do
  for mk, e in sorted(t) do
    local key = k .. ':' .. mk
    local sn = 'uiobject_method_' .. safename(k) .. '_' .. safename(mk)
    emit_stub_entry_statics(sn, { impldata = e.implimpl, chunkname = e.implimpl.src or key })
  end
end
emit('')

-- Per-type UIObject method arrays and type array
for k, t in sorted(uimethodimpls) do
  emit('static const struct wowless_uiobject_method_entry uiobject_methods_%s[] = {', safename(k))
  for mk, e in sorted(t) do
    local sn = 'uiobject_method_' .. safename(k) .. '_' .. safename(mk)
    emit('  {%s, %s, &impldata_%s, %d},', cstring(mk), sn, sn, e.implimpl.delegate and 1 or 0)
  end
  emit('  {NULL, NULL, NULL, 0}')
  emit('};')
end
emit('static const struct wowless_uiobject_type_entry uiobject_type_entries[] = {')
for k in sorted(uiobjectdata) do
  emit('  {%s, uiobject_methods_%s},', cstring(k), safename(k))
end
emit('  {NULL, NULL}')
emit('};')
emit('')
for k, e in sorted(eventcfg) do
  local payload = e.payload
  local stride = e.stride or 0
  local nfixed = #payload - stride
  emit('static int eventcheck_%s(lua_State *L) {', safename(k))
  emit('  int n = lua_gettop(L);')
  if stride > 1 then
    emit('  if (n < %d || (n - %d) %% %d != 0) {', nfixed, nfixed, stride)
    emit(
      '    return luaL_error(L, "wrong number of return values to %%q: want stride %d, got %%d", %s, n);',
      stride,
      cstring(k)
    )
    emit('  }')
  elseif stride == 0 then
    emit('  wowless_stubchecknreturns(L, n, %d, %s);', nfixed, cstring(k))
  end
  for i = 1, nfixed do
    local out = payload[i]
    local nilable = out.nilable
    emit('  %s;', dispatch(coutputtypes, out.type, nilable, i))
  end
  if stride > 0 then
    emit('  for (int i = %d; i < n; i += %d) {', nfixed, stride)
    for j = 1, stride do
      local out = payload[nfixed + j]
      local nilable = out.nilable
      emit('    %s;', dispatch(coutputtypes, out.type, nilable, string.format('i + %d', j)))
    end
    emit('  }')
  end
  emit('  return n;')
  emit('}')
  emit('')
end
emit('static const luaL_Reg eventcheck_reg[] = {')
for k in sorted(eventcfg) do
  emit('  {%s, eventcheck_%s},', cstring(k), safename(k))
end
emit('  {NULL, NULL}')
emit('};')
emit('')
emit('int luaopen_build_products_%s_stubs(lua_State *L) {', product)
emit('  lua_newtable(L);')
emit('  lua_pushlightuserdata(L, (void *)&stubs_spec);')
emit('  lua_pushcclosure(L, wowless_load_stubs, 1);')
emit('  lua_setfield(L, -2, "load");')
emit('  lua_pushcfunction(L, wowless_uiobject_new);')
emit('  lua_setfield(L, -2, "new");')
emit('  lua_pushlightuserdata(L, (void *)lo_types);')
emit('  lua_pushcclosure(L, wowless_load_luaobject_stubs, 1);')
emit('  lua_setfield(L, -2, "loadluaobjects");')
emit('  lua_pushlightuserdata(L, (void *)uiobject_type_entries);')
emit('  lua_pushcclosure(L, wowless_load_uiobject_method_stubs, 1);')
emit('  lua_setfield(L, -2, "loaduiobjectmethods");')
emit('  lua_pushlightuserdata(L, (void *)eventcheck_reg);')
emit('  lua_pushcclosure(L, wowless_load_eventcheck_stubs, 1);')
emit('  lua_setfield(L, -2, "loadevents");')
emit('  return 1;')
emit('}')

local cf = assert(io.open(args.coutput, 'w'))
cf:write(table.concat(lines, '\n'))
cf:write('\n')
cf:close()

local outfn = args.output or ('build/products/' .. args.product .. '/data.lua')
local tu = require('tools.util')
tu.writedeps(outfn, deps)
require('pl.file').write(outfn, tu.returntable(data))
