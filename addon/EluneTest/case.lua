local _, G = ...

_G.EluneScriptcaseFailures = {}

-- Case name prefixes that name a category of behavior rather than an API.
local categories = {
  Coroutines = true,
  Metatables = true,
  Tables = true,
  tables = true,
}

-- Cases for an API this client does not have are skipped.
local function isabsentapi(name)
  local prefix = assert(name:match('^([^:]+):'), name)
  if categories[prefix] or prefix:match('^OP_') then
    return false
  end
  local value = _G
  for part in prefix:gmatch('[^.]+') do
    value = type(value) == 'table' and value[part] or nil
  end
  return value == nil
end

-- Cases that also depend on behavior some clients do not share. check.lua
-- asserts each one names a loaded case.
local inapplicable = {
  -- Some clients lack string.ltrim and string.rtrim.
  ['string.trim: handles null bytes'] = function()
    return not string.ltrim or not string.rtrim
  end,
  -- Some clients' table.count is their own three-count function.
  ['table.count: reports usage for a non-table argument'] = function()
    return select('#', table.count({})) ~= 1
  end,
}

G.inapplicable = inapplicable

-- Every case name seen, skipped or not.
G.seen = {}

_G.case = function(name, func)
  G.seen[name] = true
  if isabsentapi(name) or inapplicable[name] and inapplicable[name]() then
    return
  end
  local olderrorhandler = geterrorhandler()
  local errors = {}
  seterrorhandler(function(err)
    table.insert(errors, err)
  end)
  securecall(func)
  if olderrorhandler then
    seterrorhandler(olderrorhandler)
  end
  if #errors > 0 then
    _G.EluneScriptcaseFailures[name] = errors
  end
end
