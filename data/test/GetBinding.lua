local T, GetBinding, GetNumBindings = ...
-- WowlessBindings's Bindings.xml declares these, a header first, with and
-- without bodies, and one whose body does not compile; the client lists every
-- one, in order. It then declares WOWLESSBINDINGS_BODY again, with its own
-- header, which the client ignores.
local expected = {
  { 'HEADER_WOWLESSBINDINGS', 'ADDONS' },
  { 'WOWLESSBINDINGS_NOBODY', 'ADDONS' },
  { 'WOWLESSBINDINGS_BODY', 'ADDONS' },
  { 'WOWLESSBINDINGS_RUNONUP', 'ADDONS' },
  { 'CLICK WowlessBindingsA:LeftButton', 'ADDONS' },
  { 'CLICK WowlessBindingsB:LeftButton', 'ADDONS' },
  { 'WOWLESSBINDINGS_BAD', 'ADDONS' },
}
local indexes = {}
for i = 1, GetNumBindings() do
  local command = GetBinding(i)
  if command:find('WOWLESSBINDINGS') or command:find('WowlessBindings') then
    table.insert(indexes, i)
  end
end
local tests = {
  count = function()
    T.assertEquals(#expected, #indexes)
  end,
}
for k, e in ipairs(expected) do
  tests[e[1]] = function()
    return T.match(2, e[1], e[2], GetBinding(indexes[k]))
  end
end
return tests
