local deps = {}
local computeEnumMeta = require('tools.enum').computeMeta
local sorted = require('pl.tablex').sort

local function readfile(f)
  deps[f] = true
  return assert((require('pl.file').read(f)))
end

local function parseyaml(f)
  return require('wowapi.yaml').parse(readfile(f))
end

-- Parsed files are shared, so callers must not modify them.
local yamls = {}
local function readyaml(f)
  local t = yamls[f]
  if not t then
    t = parseyaml(f)
    yamls[f] = t
  end
  return t
end

local interfaces, gametypes = require('tools.tocinfo')(readyaml)

local function perproduct(p, f)
  return readyaml(('data/products/%s/%s.yaml'):format(p, f))
end

local function tpath(t, ...)
  for i = 1, select('#', ...) do
    assert(type(t) == 'table')
    t = t[(select(i, ...))]
    if t == nil then
      return nil
    end
  end
  return t
end

-- Joins names for a Usage: string, bracketing a trailing run of nilable
-- args (e.g. "table [, value]") to match the real client's convention.
-- Requires the list to be shaped exactly [non-nilables..., nilables...]
-- (hard errors on interleaving) and rejects a strided (variadic) list,
-- since bracket notation doesn't apply to either. Kept in sync with
-- tools/prep.lua's own names(), which builds the same string embedded in
-- the generated C stub.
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

-- Output names in a usage string are never bracketed. Kept in sync with
-- tools/prep.lua's own outnames().
local function outnames(list, stride)
  assert(not stride or stride == 0, 'outnames: stride not supported')
  local t = {}
  for _, item in ipairs(list or {}) do
    table.insert(t, item.name)
  end
  return table.concat(t, ', ')
end

-- Input types the addon's genusage tests can supply right and wrong values
-- for, each with the text the client puts before "Usage: ..." when a non-nil
-- argument fails its check, if any. Kept in sync with tools/prep.lua's
-- genusagedetails.
local genusagetypes = {
  any = {},
  finitenumber = { detail = 'must be a finite number' },
  int32 = { detail = 'outside of expected range -2147483648 to 2147483647' },
  nominalfinitenumber = { detail = 'must be a finite number' },
  number = {},
  strictnumber = {},
  string = {},
  table = {},
}

local function genusage(fullname, api)
  if not api.genusage then
    return nil
  end
  assert(not api.instride, fullname)
  local inputs = {}
  for _, input in ipairs(api.inputs) do
    local gt = assert(genusagetypes[input.type], fullname)
    table.insert(inputs, {
      detail = gt.detail,
      nilable = input.nilable or input.default ~= nil,
      type = input.type,
    })
  end
  return {
    inputs = inputs,
    usage = ('local %s = %s(%s)'):format(outnames(api.outputs, api.outstride), fullname, names(api.inputs)),
  }
end

local function renderXml(x)
  local function doRenderXml(y, n, t)
    if type(y) == 'string' then
      table.insert(t, y)
      return
    end
    local attrs = {}
    for k in pairs(y) do
      if type(k) == 'string' and k ~= 'tag' then
        table.insert(attrs, k)
      end
    end
    table.sort(attrs)
    local tt = { (' '):rep(n), '<', y.tag }
    for _, k in ipairs(attrs) do
      table.insert(tt, (' %s=\'%s\''):format(k, tostring(y[k])))
    end
    if #y == 0 then
      table.insert(tt, ' />')
      table.insert(t, table.concat(tt))
    else
      table.insert(tt, '>')
      table.insert(t, table.concat(tt))
      for _, v in ipairs(y) do
        doRenderXml(v, n + 2, t)
      end
      table.insert(t, table.concat({ (' '):rep(n), '</', y.tag, '>' }))
    end
  end
  local t = {}
  doRenderXml(x, 0, t)
  return table.concat(t, '\n')
end

local xmlcontainment = require('tools.xmlcontainment')

-- <Layer> is the generic, impl:transparent container built for
-- LayeredRegion tags (Texture/FontString/...): whenever it's one of a
-- tag's tied shortest-path candidates, it's always a legal, no-extra-
-- object-identity placement, so it's passed as frameChains's preferred
-- tie-break -- e.g. FontString is otherwise also tied between
-- EditBox/MessageFrame/SimpleHTML, each of which would need its own
-- synthetic instance for no benefit.
local function frameChains(p)
  return xmlcontainment.chains(perproduct(p, 'xml'), 'Frame', 'Layer')
end

-- Per-type field/method data (fields, their init defaults, and which
-- methods getter/set them), flattened across the inherits chain. Shared by
-- the uiobjectapis ptablemap entry and discoverCases below.
local uiobjectApisByProduct = {}
local function computeUiobjectApis(p)
  if uiobjectApisByProduct[p] then
    return uiobjectApisByProduct[p]
  end
  -- Not perproduct, because this modifies it.
  local uiobjects = parseyaml(('data/products/%s/uiobjects.yaml'):format(p))
  local allscripts = {}
  for _, product in ipairs(readyaml('data/products.yaml')) do
    for scripttype in pairs(perproduct(product, 'scripttypes')) do
      allscripts[scripttype] = true
    end
    for scripttype in pairs(tpath(perproduct(product, 'docs'), 'lies', 'extra_scripttypes') or {}) do
      allscripts[scripttype] = true
    end
  end
  for _, cfg in pairs(uiobjects) do
    cfg.fieldinitoverrides = cfg.fieldinitoverrides or {}
  end
  for k, cfg in pairs(uiobjects) do
    cfg.isa = {}
    for k2, cfg2 in pairs(uiobjects) do
      cfg.isa[k2] = false
      if cfg2.objectType then
        cfg.isa[cfg2.objectType] = false
      end
    end
    if not cfg.virtual or cfg.objectType then
      cfg.isa[cfg.objectType or k] = true
    end
  end
  local function fixup(cfg)
    for inhname in pairs(cfg.inherits) do
      local inh = uiobjects[inhname]
      fixup(inh)
      for n, f in pairs(inh.fieldinitoverrides) do
        cfg.fieldinitoverrides[n] = f
      end
      for n, f in pairs(inh.fields) do
        cfg.fields[n] = f
      end
      for n, m in pairs(inh.methods) do
        cfg.methods[n] = cfg.methods[n] or m -- overrides
      end
      if inh.scripts then
        cfg.scripts = cfg.scripts or {}
        for n in pairs(inh.scripts) do
          cfg.scripts[n] = {}
        end
      end
      for ik, iv in pairs(inh.isa) do
        if iv then
          cfg.isa[ik] = true
        end
      end
    end
  end
  for _, cfg in pairs(uiobjects) do
    fixup(cfg)
  end
  local t = {}
  for k, v in pairs(uiobjects) do
    local ft = {}
    for fk, fv in pairs(v.fields) do
      local init = fv.init
      local override = v.fieldinitoverrides[fk]
      if override ~= nil then
        init = override
      end
      ft[fk] = {
        dynamicinit = fv.dynamicinit,
        getters = {},
        init = init,
      }
    end
    local mt = {}
    for mk, mv in pairs(v.methods) do
      mt[mk] = true
      for gk, gv in ipairs(mv.impl and mv.impl.getter or {}) do
        table.insert(ft[gv.name].getters, { index = gk, method = mk })
      end
    end
    for fk, fv in pairs(ft) do
      if fv.dynamicinit then
        ft[fk] = nil
      end
    end
    -- TODO remove these super duper field hacks
    ft.parent = nil
    if v.singleton then
      ft = {}
    elseif k == 'EditBox' then
      ft.shown.init = false
    end
    local st = {}
    for scripttype in pairs(allscripts) do
      st[scripttype] = not not (v.scripts and v.scripts[scripttype])
    end
    t[k] = {
      fields = ft,
      isa = v.isa,
      methods = mt,
      objtype = v.objectType or k,
      scripts = st,
      singleton = v.singleton,
      virtual = v.virtual,
    }
  end
  for _, product in ipairs(readyaml('data/products.yaml')) do
    for k in pairs(perproduct(product, 'uiobjects')) do
      if not t[k] then
        t[k] = { unsupported = true }
      end
    end
  end
  uiobjectApisByProduct[p] = t
  return t
end

-- Which positions (2..#chain, i.e. excluding the root Frame itself) in a
-- frameChains chain create a real, separately-addressable uiobject -- the
-- ones that need a parentKey in the generated XML and a hop in objectPath.
-- Pure grouping tags in the chain (Layers/Layer/Frames/Animations/...) have
-- no uiobjects.yaml entry: they splice their contents into the enclosing
-- real object at runtime rather than creating one of their own, so they're
-- skipped here.
local function identityHops(uiobjectApis, chain)
  local hops = {}
  for i = 2, #chain do
    if uiobjectApis[chain[i]] then
      table.insert(hops, i)
    end
  end
  return hops
end

-- The parentKey for the n-th (1-indexed) of a case's `total` identity
-- hops. The last hop is always the case's own test object and keeps the
-- plain candidate key; any earlier identity hop (so far, only an
-- AnimationGroup on the way to an Animation) is scaffolding required to
-- legally nest the test object at all, and needs a per-candidate-unique
-- key of its own so candidates don't collide by sharing one AnimationGroup
-- (and, with it, its field defaults) -- the exact suffix scheme doesn't
-- matter beyond that, since it's never read back, only used to link a
-- wrapper element to its child in the same generated file.
local function hopKey(key, n, total)
  return n == total and key or (key .. '_' .. n)
end

-- objectPath hops from the root Frame to a case's generated test object,
-- keyed the same way ptablemap.templates and 'templatexml' below build the
-- corresponding parentKey chain in the actual XML (see identityHops).
local function objectPath(uiobjectApis, chain, key)
  local hops = identityHops(uiobjectApis, chain)
  local path = {}
  for n in ipairs(hops) do
    table.insert(path, hopKey(key, n, #hops))
  end
  return path
end

-- Nests a candidate's XML element inside its case's full chain of wrapper
-- tags (see frameChains), from the child directly under the root Frame
-- down to the leaf that carries the tested attribute -- assigning
-- parentKey to each identity hop along the way (see identityHops/hopKey,
-- kept in sync with objectPath above) and the candidate's attribute value
-- to the leaf.
local function templateElement(uiobjectApis, chain, attrKey, key, value)
  local hops = identityHops(uiobjectApis, chain)
  local hopIndex = {}
  for n, i in ipairs(hops) do
    hopIndex[i] = n
  end
  local total = #hops
  local element
  for i = #chain, 2, -1 do
    local e = { tag = chain[i] }
    if hopIndex[i] then
      e.parentKey = hopKey(key, hopIndex[i], total)
    end
    if i == #chain then
      e[attrKey] = value
    end
    if element then
      table.insert(e, element)
    end
    element = e
  end
  return element
end

-- Every (tag, attribute) pair typed stringenum:/enum:, for tags reachable
-- from Frame (see frameChains), whose impl is field-based
-- (data/schemas/xml.yaml's attribute impl taggedunion also allows
-- method/internal/loadfile/scope, or no impl at all) -- these are
-- eligible for per-product XML-attribute-value template tests. Resolve
-- the field's default and real getter method via computeUiobjectApis's
-- already-computed, inherits-flattened field/getter data, rather than
-- re-deriving either from string transforms.
--
-- frameChains doesn't guarantee every tag has one unambiguous chain (see
-- its comment, and issue #781) -- only assert that here, lazily, for a
-- chain a case actually needs, rather than requiring the whole schema to
-- be unambiguous up front.
local function discoverCases(p)
  local chains, ambiguous = frameChains(p)
  local uiobjectApis = computeUiobjectApis(p)
  local cases = {}
  for tag, tdef in pairs(perproduct(p, 'xml')) do
    if chains[tag] then
      for attrKey, attrDef in pairs(tdef.attributes or {}) do
        local ty = attrDef.type
        local fieldName = (ty.stringenum or ty.enum) and attrDef.impl and attrDef.impl.field
        if fieldName then
          local fv = uiobjectApis[tag].fields[fieldName]
          local chain = chains[tag]
          for _, t in ipairs(chain) do
            assert(not ambiguous[t], ('%s.%s: no unambiguous chain to %s (see #781)'):format(tag, attrKey, t))
          end
          table.insert(cases, {
            chain = chain,
            getter = fv.getters[1].method,
            id = tag:lower() .. '_' .. attrKey,
            init = fv.init,
            warnsinvalid = attrDef.warnsoninvalid,
            xmlAttrKey = attrKey,
            xmlTag = tag,
          })
        end
      end
    end
  end
  return cases
end

local function attrMembers(p, case)
  local tdef = perproduct(p, 'xml')[case.xmlTag]
  local attrDef = tdef and tdef.attributes[case.xmlAttrKey]
  if not attrDef then
    return {}
  end
  local ty = attrDef.type
  if ty.stringenum then
    local members = {}
    for name in pairs(perproduct(p, 'stringenums')[ty.stringenum]) do
      members[name] = name
    end
    return members
  elseif ty.enum then
    local e = perproduct(p, 'enums')[ty.enum]
    return e and e.values or {}
  end
  error('unsupported template-case attribute type for ' .. case.id)
end

-- Native candidates from this product's own data (plus a lowercase variant
-- per stringenum member, to check case-insensitive attribute parsing),
-- then a negative pass unioning in other products' foreign values: values
-- valid elsewhere but not native to this product, expecting this
-- product's own field default (mirrors the events ptablemap entry below).
-- Also always includes a guaranteed-nonsense negative case, so this
-- coverage doesn't depend on products having diverged.
local function computeCandidates(p, case)
  local candidates = {}
  local native = {}
  for name, expected in pairs(attrMembers(p, case)) do
    native[name:upper()] = true
    table.insert(candidates, { expected = expected, suffix = name:lower(), value = name })
    if type(expected) == 'string' then
      table.insert(candidates, { expected = expected, suffix = name:lower() .. '_lower', value = name:lower() })
    end
  end
  local seenForeign = {}
  for _, product in ipairs(readyaml('data/products.yaml')) do
    if product ~= p then
      for name in pairs(attrMembers(product, case)) do
        local upper = name:upper()
        if not native[upper] and not seenForeign[upper] then
          seenForeign[upper] = true
          table.insert(
            candidates,
            { expected = case.init, suffix = name:lower(), value = name, warnsinvalid = case.warnsinvalid }
          )
        end
      end
    end
  end
  assert(not native.NONSENSE, 'nonsense is apparently not nonsense for ' .. case.id)
  table.insert(
    candidates,
    { expected = case.init, suffix = 'nonsense', value = 'nonsense', warnsinvalid = case.warnsinvalid }
  )
  return candidates
end

-- Every tag known to this product's xml.yaml that's *not* a legal direct
-- child of `parentTag`, per the schema's own containment relation (see
-- xmlcontainment.legalChildren). A real client warns "Unrecognized
-- XML: %s" for a rejected tag exactly the same way it does for a tag
-- it's never heard of at all (see wowless/modules/xml.lua's
-- containmentwarnings-flagged run(), issue #877), so that's the only
-- outcome to check here.
--
-- Deliberately one-sided: a rejected tag is turned away before any
-- attribute or content processing even starts (see run()'s early
-- return on a failed containment check), so nothing here ever risks
-- reaching object-creation code. Legal children are left comprehensively
-- covered by spec/wowless/modules/xml_spec.lua's own sweep instead,
-- which calls wowless/modules/xml.lua directly (never creating a live
-- object either way, legal or not) rather than through this addon's
-- full xmleval/uiobjectloader pipeline -- accepted candidates here would
-- actually get instantiated for real, and some (e.g. a singleton like
-- Minimap, or FontFamily's own hand-dispatched required substructure)
-- aren't safe to self-close blindly. Since none of that applies to
-- rejected candidates, this stays a simple one-sided list for now.
--
-- Reusable as-is for any `parentTag`, not just 'Ui': the only thing
-- specific to testing Ui's own children right now is the single call
-- site below (see warningBatchItems), which places candidates as bare
-- top-level siblings since Ui itself needs no wrapping. Testing a
-- deeper tag's children would additionally need nesting the candidates
-- inside an established, already-verified-legal chain down to that tag
-- -- left for later.
local function illegalChildren(p, parentTag)
  local xml = perproduct(p, 'xml')
  local legal = xmlcontainment.legalChildren(xml, parentTag)
  local tags = {}
  for tag in sorted(xml) do
    if not legal[tag] then
      table.insert(tags, tag)
    end
  end
  return tags
end

-- wowless/modules/warningqueue.lua's DrainWarnings caps real LUA_WARNING
-- delivery at 100 per frame, matching client-verified real behavior: a
-- real client silently drops anything past the 100th queued in one
-- frame's drain. A document that queues more than that in one shot (like
-- illegalChildren(p, 'Ui')'s ~148 candidates) can't be exercised
-- through the addon test suite's regular startup load, so those items
-- get split into WowlessBatchN LoadOnDemand addons instead -- one
-- generated per-product directory per batch, each with its own toc and
-- a <Ui> document holding just that batch's slice, loaded one at a time
-- by asynctests.lua's driver, paced a real frame apart so each batch's
-- warnings get their own drain.
--
-- warningBatchItems/batchSlice are deliberately generic (a flat item
-- list in, a same-shaped slice out) rather than containment-specific --
-- illegalChildren(p, 'Ui') is the only source today, but an unrelated
-- future test that queues more than 100 LUA_WARNINGs from one document
-- can reuse this same batching machinery by supplying its own item
-- list, without renaming anything here.
local warningBatchSize = 90

local function warningBatchItems(p)
  local items = {}
  for _, tag in ipairs(illegalChildren(p, 'Ui')) do
    table.insert(items, { tag = tag })
  end
  return items
end

local function batchSlice(items, batchIndex, batchSize)
  local slice = {}
  for i = (batchIndex - 1) * batchSize + 1, math.min(batchIndex * batchSize, #items) do
    table.insert(slice, items[i])
  end
  return slice
end

-- Top-level elements for the addon's regions tests: for each type that
-- xml.yaml gives elements that create a region and set it on their parent, a
-- frame that uses a template that inherits another one. Each of the two
-- templates has a texture in <Layers>, a child frame, and then all of those
-- elements, in reverse alphabetical order in the base template and in
-- alphabetical order in the derived one, but always those of an ancestor type
-- first and a thumb right after its texture. In the base template that is the
-- order of FrameXML's own ColorSelect, wheel first. A version with the two
-- orders swapped and no special case for thumbs crashed the wow_classic_era
-- 1.15.9.71313 client (issue #978).
--
-- KeyValues hold what the order in xml.yaml leads to, so what these tests
-- check is that xml.yaml matches the client. The client's order can't be
-- expressed there for elements above <Layers> (issue #968), so there are none.
local function regionTestElements(p)
  local xml = perproduct(p, 'xml')
  local ranks = require('tools.xmlorder').ranks(xml)
  local tagsByType = {}
  for tag, def in sorted(xml) do
    local call = type(def.impl) == 'table' and def.impl.call
    -- TODO ask whether the type is a region instead of naming types -- issue #978
    if call and call.argument == 'self' and (def.extends == 'Texture' or def.extends == 'FontString') then
      tagsByType[call.parenttype] = tagsByType[call.parenttype] or {}
      table.insert(tagsByType[call.parenttype], tag)
    end
  end

  local frames = { tag = 'Frames' }
  local elements = {}
  for ty in sorted(tagsByType) do
    local function template(prefix, reverse)
      local steps = { { region = prefix .. 'Layers', tag = 'Layers' }, { kid = prefix .. 'Frames', tag = 'Frames' } }
      local chain = {}
      local t = ty
      while t do
        table.insert(chain, 1, t)
        t = xml[t].extends
      end
      for _, ancestor in ipairs(chain) do
        local tags = {}
        for i, tag in ipairs(tagsByType[ancestor] or {}) do
          tags[i] = tag
        end
        -- TODO sort alphabetically with the wheel explicitly first -- issue #978
        table.sort(tags, function(a, b)
          local ka, kb = a:gsub('Thumb', ''), b:gsub('Thumb', '')
          if ka == kb then
            return a < b
          end
          return (ka < kb) ~= reverse
        end)
        for _, tag in ipairs(tags) do
          table.insert(steps, { region = prefix .. tag, tag = tag })
        end
      end
      return steps
    end
    local templates = { Base = template('Base', true), Derived = template('Derived', false) }

    -- Steps run by rank, then base template first, then in document order.
    local order = {}
    for _, prefix in ipairs({ 'Base', 'Derived' }) do
      for _, step in ipairs(templates[prefix]) do
        step.index = #order + 1
        step.rank = ranks[step.tag] or ranks.rest
        table.insert(order, step)
      end
    end
    table.sort(order, function(a, b)
      if a.rank ~= b.rank then
        return a.rank < b.rank
      end
      return a.index < b.index
    end)

    local regions, created = {}, {}
    for _, step in ipairs(order) do
      if step.kid then
        step.seen = #regions
      else
        table.insert(regions, step.region)
        created[step.region] = #regions
      end
    end
    local keyvalues = {
      tag = 'KeyValues',
      { key = 'expectedOrder', tag = 'KeyValue', value = table.concat(regions, ' ') },
    }

    for prefix, steps in sorted(templates) do
      local name = 'WowlessGeneratedRegions' .. ty .. prefix
      local e = { name = name, tag = ty, virtual = true }
      if prefix == 'Derived' then
        e.inherits = 'WowlessGeneratedRegions' .. ty .. 'Base'
      end
      table.insert(e, { tag = 'Size', x = 100, y = 50 })
      local layers = prefix .. 'Layers'
      local previous = layers
      for _, step in ipairs(steps) do
        if step.tag == 'Layers' then
          table.insert(e, {
            tag = 'Layers',
            {
              tag = 'Layer',
              {
                name = '$parent' .. step.region,
                parentKey = step.region,
                tag = 'Texture',
                { tag = 'Size', x = 10, y = 10 },
              },
            },
          })
        elseif step.tag == 'Frames' then
          table.insert(e, {
            tag = 'Frames',
            {
              parentKey = step.kid,
              tag = 'Frame',
              { tag = 'KeyValues', { key = 'expectedSeen', tag = 'KeyValue', type = 'number', value = step.seen } },
              {
                tag = 'Scripts',
                { tag = 'OnLoad', 'self.seen = select(\'#\', self:GetParent():GetRegions())' },
              },
            },
          })
        else
          local region = { name = '$parent' .. step.region, parentKey = step.region, tag = step.tag }
          -- TODO ask whether the tag accepts file instead -- issue #978
          if xml[step.tag].extends == 'Texture' then
            region.file = 'Interface\\Icons\\Temp'
          end
          -- The client ignores a thumb's anchors, which wowless doesn't model, so
          -- thumbs have none here and nothing is anchored to one.
          -- TODO model where the client puts thumbs and test it -- issue #978
          if not step.tag:find('Thumb') then
            local function target(other)
              return created[other] < created[step.region] and other or nil
            end
            local key, to = target(layers), target(previous)
            if key and to then
              table.insert(region, {
                tag = 'Anchors',
                { point = 'TOPLEFT', relativeKey = '$parent.' .. key, tag = 'Anchor' },
                { point = 'BOTTOMRIGHT', relativeTo = '$parent' .. to, tag = 'Anchor' },
              })
              table.insert(keyvalues, { key = step.region .. 'Anchors', tag = 'KeyValue', value = key .. ' ' .. to })
            end
            previous = step.region
          end
          table.insert(e, region)
        end
      end
      table.insert(elements, e)
    end
    table.insert(frames, {
      inherits = 'WowlessGeneratedRegions' .. ty .. 'Derived',
      name = 'WowlessGeneratedRegions' .. ty,
      tag = ty,
      keyvalues,
    })
  end
  table.insert(elements, { name = 'WowlessGeneratedRegionTests', tag = 'Frame', frames })
  return elements
end

-- Builds the WowlessGeneratedXmlTests root shared by the 'templatexml'
-- file (rendered to text as templates.xml) and the templates ptablemap
-- entry. Also appends, as sibling top-level elements (no wrapper/nesting
-- machinery needed, since these all attach directly under the
-- document's own <Ui> root), one non-virtual, self-closing instantiation
-- per XML tag whose impl is 'unknowntype' on this product (see
-- xmleval.lua's loadElement, issue #863).
--
-- illegalChildren(p, 'Ui') candidates are deliberately NOT instantiated
-- here: unlike the small, fixed unknowntype set, that list is large
-- enough to exceed wowless/modules/warningqueue.lua's 100-per-frame
-- LUA_WARNING delivery cap if queued from one synchronously-loaded
-- document -- see warningBatchItems/batchSlice above and the
-- WowlessBatchN generation below instead.
local function buildTemplatesXml(p, uiobjectApis)
  local root = { name = 'WowlessGeneratedXmlTests', tag = 'Frame' }
  for _, case in ipairs(discoverCases(p)) do
    for _, c in ipairs(computeCandidates(p, case)) do
      local key = case.id .. '_' .. c.suffix
      table.insert(root, templateElement(uiobjectApis, case.chain, case.xmlAttrKey, key, c.value))
    end
  end
  local ui = { root, tag = 'Ui' }
  for name, def in sorted(perproduct(p, 'xml')) do
    if def.impl == 'unknowntype' then
      table.insert(ui, { tag = name })
    end
  end
  for _, e in ipairs(regionTestElements(p)) do
    table.insert(ui, e)
  end
  return renderXml(ui)
end

-- Positive gametype tokens for a product's config toc record.
local function positiveGameTypes(toccfg)
  local positives = { [toccfg.family:lower()] = true, [toccfg.gametype:lower()] = true }
  if toccfg.gametypealias then
    positives[toccfg.gametypealias] = true
  end
  return positives
end

local function expectedGameTypes(p)
  local excluded = perproduct(p, 'config').toc.excludedgametypes
  local expected = {}
  for name in pairs(gametypes) do
    if not excluded[name] then
      expected[name] = true
    end
  end
  return expected
end

-- Token lists for the combo tests, which exercise a single multi-token
-- AllowLoadGameType/ExcludeLoadGameType directive rather than one token
-- per marker -- confirming the real client's OR-across-tokens semantics,
-- not just single-token filtering.
local combos = { 'AllKnown', 'AllExclusions', 'AllExclusionsPlusNonsense' }
local directives = { 'Allow', 'Exclude' }

local function comboTokenLists(p)
  local toccfg = perproduct(p, 'config').toc

  local allExclusions = {}
  for k in pairs(toccfg.excludedgametypes) do
    table.insert(allExclusions, k)
  end
  table.sort(allExclusions)

  local knownSet = positiveGameTypes(toccfg)
  for k in pairs(toccfg.excludedgametypes) do
    knownSet[k] = true
  end
  local allKnown = {}
  for k in pairs(knownSet) do
    table.insert(allKnown, k)
  end
  table.sort(allKnown)

  -- Nonsense is every token this product treats as unknown, i.e. neither
  -- matches nor excludes.
  local nonsense = {}
  for k in pairs(gametypes) do
    if not knownSet[k] then
      table.insert(nonsense, k)
    end
  end
  table.sort(nonsense)

  local allExclusionsPlusNonsense = {}
  for _, t in ipairs(allExclusions) do
    table.insert(allExclusionsPlusNonsense, t)
  end
  for _, t in ipairs(nonsense) do
    table.insert(allExclusionsPlusNonsense, t)
  end

  return {
    AllKnown = allKnown,
    AllExclusions = allExclusions,
    AllExclusionsPlusNonsense = allExclusionsPlusNonsense,
  }
end

local ptablemap = {
  build = function(p)
    return 'Build', perproduct(p, 'build')
  end,
  config = function(p)
    return 'Config', perproduct(p, 'config')
  end,
  containment = function(p)
    local warnings = {}
    for _, tag in ipairs(illegalChildren(p, 'Ui')) do
      table.insert(warnings, 'Unrecognized XML: ' .. tag)
    end
    return 'ContainmentWarnings', warnings
  end,
  cvars = function(p)
    return 'CVars', perproduct(p, 'cvars')
  end,
  events = function(p)
    local t = {}
    for k, v in pairs(perproduct(p, 'events')) do
      t[k] = {
        callback = v.callback or false,
        registerable = not v.noscript,
        restricted = v.restricted,
      }
    end
    for _, product in ipairs(readyaml('data/products.yaml')) do
      -- Events docs.yaml lists as extra (documented but absent from the
      -- client) get the same negative test.
      local extras = tpath(perproduct(product, 'docs'), 'lies', 'extra_events') or {}
      for _, set in ipairs({ perproduct(product, 'events'), extras }) do
        for k in pairs(set) do
          if not t[k] then
            t[k] = {
              callback = false,
              registerable = false,
            }
          end
        end
      end
    end
    return 'Events', t
  end,
  expectedgametypes = function(p)
    return 'ExpectedGameTypes', expectedGameTypes(p)
  end,
  globalapis = function(p)
    local config = perproduct(p, 'config')
    local t = {}
    for name, api in pairs(perproduct(p, 'apis')) do
      if not name:find('%.') and not api.secureonly then
        local vv = {
          genusage = genusage(name, api),
          overwritten = tpath(config, 'addon', 'overwritten_apis', name) and true,
          protected = api.protected,
          unsupported = api.unsupported,
        }
        t[name] = next(vv) and vv or true
      end
    end
    return 'GlobalApis', t
  end,
  globals = function(p)
    local t = {}
    for k, v in pairs(perproduct(p, 'globals')) do
      t[k] = v
    end
    local enums = {}
    local metafix = perproduct(p, 'config').runtime.enummetafix
    for name, enum in pairs(perproduct(p, 'enums')) do
      enums[name] = enum.values
      enums[name .. 'Meta'] = computeEnumMeta(enum.values, metafix)
    end
    t.Enum = enums
    return 'Globals', t
  end,
  impltests = function(p)
    local test = readyaml('data/test.yaml')
    local impl_to_apis = {}
    for name, api in pairs(perproduct(p, 'apis')) do
      if api.impl then
        if not impl_to_apis[api.impl] then
          impl_to_apis[api.impl] = {}
        end
        impl_to_apis[api.impl][name] = true
      end
    end
    local t = {}
    for test_name, impls_set in pairs(test) do
      local implsets = {}
      local skip = false
      for impl_name in sorted(impls_set) do
        local api_set = impl_to_apis[impl_name]
        if not api_set then
          skip = true
          break
        end
        local api_list = {}
        for name in sorted(api_set) do
          table.insert(api_list, name)
        end
        table.insert(implsets, api_list)
      end
      if not skip then
        t[test_name] = { implsets = implsets, src = readfile('data/test/' .. test_name .. '.lua') }
      end
    end
    return 'ImplTests', t
  end,
  luaobjects = function(p)
    local raw = perproduct(p, 'luaobjects')
    -- For each luaobject type, a mapping of method name to the luaobject type it came from.
    local t = {}
    local function pop(k)
      if t[k] then
        return
      end
      local v = raw[k]
      local methods = {}
      if v.inherits then
        pop(v.inherits)
        for mk, mv in pairs(t[v.inherits]) do
          methods[mk] = mv
        end
      end
      for mk in pairs(v.methods or {}) do
        methods[mk] = k
      end
      t[k] = methods
    end
    for k in pairs(raw) do
      pop(k)
    end
    for k, v in pairs(raw) do
      if v.virtual then
        t[k] = nil
      end
    end
    -- Method partition: name from base type to list of names from all derived types.
    local mp = {}
    for k, v in pairs(t) do
      for vk, vv in pairs(v) do
        local ck = vv .. '/' .. vk
        local cv = mp[ck]
        if not cv then
          cv = {}
          mp[ck] = cv
        end
        table.insert(cv, k .. '/' .. vk)
      end
    end
    -- Compressed method partition, more easily computable addon-side.
    local cmp = {}
    for _, v in pairs(mp) do
      table.sort(v)
      local k = table.concat(v, ',')
      assert(not cmp[k])
      cmp[k] = true
    end
    -- Type to set of method names.
    local types = {}
    for k, v in pairs(t) do
      local m = {}
      for vk in pairs(v) do
        m[vk] = true
      end
      types[k] = m
    end
    -- Universe of method names across all luaobject types in all products, so
    -- the addon can negative-test that a type lacks methods it doesn't own,
    -- even ones it can't otherwise learn about from this product alone
    -- (mirrors the events ptablemap entry above).
    local allmethodnames = {}
    for _, product in ipairs(readyaml('data/products.yaml')) do
      for _, v in pairs(perproduct(product, 'luaobjects')) do
        for mk in pairs(v.methods or {}) do
          allmethodnames[mk] = true
        end
      end
    end
    return 'LuaObjects',
      {
        allmethodnames = allmethodnames,
        methodpartition = cmp,
        types = types,
      }
  end,
  namespaceapis = function(p)
    local platform = dofile('build/runtime/platform.lua')
    local config = perproduct(p, 'config')
    local apiNamespaces = {}
    for k, api in pairs(perproduct(p, 'apis')) do
      local dot = k:find('%.')
      if dot and (not api.platform or api.platform == platform) and not api.secureonly then
        local name = k:sub(1, dot - 1)
        apiNamespaces[name] = apiNamespaces[name] or { methods = {} }
        apiNamespaces[name].methods[k:sub(dot + 1)] = api
      end
    end
    local t = {}
    for k, v in pairs(apiNamespaces) do
      local mt = {}
      for mk, api in pairs(v.methods) do
        local fullname = k .. '.' .. mk
        local tt = {
          genusage = genusage(fullname, api),
          overwritten = tpath(config, 'addon', 'overwritten_apis', fullname) and true,
        }
        mt[mk] = next(tt) and tt or true
      end
      t[k] = mt
    end
    -- A namespace named in any product's api spec or docs.yaml api lies
    -- that this product's api spec has no entries for at all is expected
    -- to be absent from the client; false marks it.
    local function nsof(k)
      local dot = k:find('%.')
      return dot and k:sub(1, dot - 1)
    end
    local specns = {}
    for k in pairs(perproduct(p, 'apis')) do
      local ns = nsof(k)
      if ns then
        specns[ns] = true
      end
    end
    for _, product in ipairs(readyaml('data/products.yaml')) do
      local lies = tpath(perproduct(product, 'docs'), 'lies') or {}
      for _, set in ipairs({ perproduct(product, 'apis'), lies.apis or {}, lies.extra_apis or {} }) do
        for k in pairs(set) do
          local ns = nsof(k)
          if ns and not specns[ns] then
            t[ns] = false
          end
        end
      end
    end
    return 'NamespaceApis', t
  end,
  scripttypes = function(p)
    return 'ScriptTypes', perproduct(p, 'scripttypes')
  end,
  templates = function(p)
    local uiobjectApis = computeUiobjectApis(p)
    local t = {}
    for _, case in ipairs(discoverCases(p)) do
      for _, c in ipairs(computeCandidates(p, case)) do
        local key = case.id .. '_' .. c.suffix
        local cfg = {
          expected = c.expected,
          getter = case.getter,
          objectPath = objectPath(uiobjectApis, case.chain, key),
        }
        if c.warnsinvalid then
          cfg.warning = ('%s %s: Invalid %s value: %s'):format(case.xmlTag, case.xmlTag, case.xmlAttrKey, c.value)
        end
        t[key] = cfg
      end
    end
    return 'Templates', t
  end,
  uiobjectapis = function(p)
    return 'UIObjectApis', computeUiobjectApis(p)
  end,
  warningbatchsize = function()
    return 'WarningBatchSize', warningBatchSize
  end,
  xml = function(p)
    return 'Xml', perproduct(p, 'xml')
  end,
}

local args = (function()
  local parser = require('argparse')()
  parser:argument('product', 'product to write addons for')
  parser:argument('output', 'directory to write addons into, replacing its contents')
  parser:argument('stamp', 'stamp file to write a depfile for')
  return parser:parse()
end)()

local files = {}
local function addfile(f, content)
  assert(files[f] == nil, 'multiple sources for ' .. f)
  files[f] = content
end

local product = args.product
local interface = '## Interface: ' .. perproduct(product, 'build').tocversion

do
  local function adddata(f, content)
    addfile('WowlessData/' .. f, content)
  end
  local datafiles = { 'templates.xml' }
  adddata('templates.xml', buildTemplatesXml(product, computeUiobjectApis(product)))
  for k, fn in sorted(ptablemap) do
    local name, t = fn(product)
    local fname = k .. '.lua'
    adddata(fname, '_G.WowlessData.' .. name .. ' = ' .. require('tools.prettywrite')(t) .. '\n')
    table.insert(datafiles, fname)
  end
  table.sort(datafiles)
  adddata('product.lua', ('_G.WowlessData = { product = %q }'):format(product))
  local lines = { interface, 'product.lua' }
  for _, fname in ipairs(datafiles) do
    table.insert(lines, fname)
  end
  local lists = comboTokenLists(product)
  for _, combo in ipairs(combos) do
    for _, directive in ipairs(directives) do
      local fname = ('GameTypesCombo%s%s.lua'):format(directive, combo)
      adddata(
        fname,
        '_G.WowlessData.GameTypeCombos = _G.WowlessData.GameTypeCombos or {}\n'
          .. ('_G.WowlessData.GameTypeCombos[%q] = true\n'):format(directive:lower() .. combo)
      )
      table.insert(lines, ('%s [%sLoadGameType %s]'):format(fname, directive, table.concat(lists[combo], ', ')))
    end
  end
  table.insert(lines, '')
  adddata('WowlessData.toc', table.concat(lines, '\n'))
end

do
  local items = warningBatchItems(product)
  for i = 1, math.ceil(#items / warningBatchSize) do
    local name = 'WowlessBatch' .. i
    local ui = { tag = 'Ui' }
    for _, item in ipairs(batchSlice(items, i, warningBatchSize)) do
      table.insert(ui, item)
    end
    addfile(('%s/%s.xml'):format(name, name), renderXml(ui))
    addfile(
      ('%s/%s.toc'):format(name, name),
      table.concat({ interface, '## LoadOnDemand: 1', name .. '.xml', '' }, '\n')
    )
  end
end

require('tools.toctests')(perproduct(product, 'config').toc, interfaces, gametypes, addfile)

local util = require('tools.util')
util.writetree(args.output, files)
util.writedeps(args.stamp, deps)
