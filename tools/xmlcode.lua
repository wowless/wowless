-- Generates XML evaluation code from a product's xml.yaml. prep.lua writes
-- the result as build.products.<product>.xmlcode, which the xmlcode module
-- instantiates for xmleval.lua.
local sorted = require('pl.tablex').sort

-- A tag's attributes, including those it inherits through extends.
local function flatAttributes(xml, k)
  local attrs = {}
  local t = xml[k]
  while t do
    for n, a in pairs(t.attributes or {}) do
      attrs[n] = attrs[n] or a
    end
    t = t.extends and assert(xml[t.extends], t.extends)
  end
  return attrs
end

local function isIdentifier(s)
  return s:match('^[%a_][%w_]*$') ~= nil
end

-- Statements applying one method= or field= attribute to obj from the
-- attribute table a.
local function applyAttribute(n, a)
  assert(isIdentifier(n), n)
  local impl = a.impl
  if impl.method then
    assert(isIdentifier(impl.method), impl.method)
    local arg = a.type == 'stringlist' and ('unpack(a.%s)'):format(n) or ('a.%s'):format(n)
    return ('obj:%s(%s)'):format(impl.method, arg)
  else
    assert(isIdentifier(impl.field), impl.field)
    return ('obj.%s = a.%s'):format(impl.field, n)
  end
end

local function generate(xml)
  local out = {}
  local function emit(fmt, ...)
    table.insert(out, fmt:format(...))
  end
  emit('return function()')
  emit('  local tags = {}')
  for k, v in sorted(xml) do
    if v.impl == 'ignore' then
      emit('  tags.%s = function() end', k:lower())
    end
  end
  -- Appliers for method= and field= attributes, per tag and phase, called
  -- as attrs[tag][phase](obj, attrs). They apply attributes in name order.
  emit('  local attrs = {}')
  for k, v in sorted(xml) do
    local byphase = {}
    for n, a in pairs(flatAttributes(xml, k)) do
      if type(a.impl) == 'table' and (a.impl.method or a.impl.field) then
        local phase = a.phase or 'middle'
        byphase[phase] = byphase[phase] or {}
        byphase[phase][n] = a
      end
    end
    if next(byphase) then
      -- xmleval.lua applies a transparent or loadstring tag's attributes to
      -- its parent, without regard to phase.
      if v.impl == 'transparent' or v.impl == 'loadstring' then
        for phase in pairs(byphase) do
          assert(phase == 'middle', k .. ' applies ' .. phase .. ' attributes to its parent')
        end
      end
      emit('  attrs.%s = {', k:lower())
      for phase, phaseattrs in sorted(byphase) do
        emit('    %s = function(obj, a)', phase)
        for n, a in sorted(phaseattrs) do
          emit('      if a.%s ~= nil then', n)
          emit('        %s', applyAttribute(n, a))
          emit('      end')
        end
        emit('    end,')
      end
      emit('  }')
    end
  end
  emit('  return {')
  emit('    attrs = attrs,')
  emit('    tags = tags,')
  emit('  }')
  emit('end')
  return table.concat(out, '\n') .. '\n'
end

return {
  generate = generate,
}
