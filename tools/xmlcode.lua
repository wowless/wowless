-- Generates XML evaluation code from a product's xml.yaml. prep.lua writes
-- the result as build.products.<product>.xmlcode, which the xmlcode module
-- instantiates for xmleval.lua.
local sorted = require('pl.tablex').sort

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
  emit('  return {')
  emit('    tags = tags,')
  emit('  }')
  emit('end')
  return table.concat(out, '\n') .. '\n'
end

return {
  generate = generate,
}
