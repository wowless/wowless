local _, G = ...

-- An inapplicable entry that names no loaded case would silently outlive an
-- upstream rename or removal of that case.
for name in pairs(G.inapplicable) do
  if not G.seen[name] then
    _G.EluneScriptcaseFailures[name] = { 'inapplicable entry names no loaded case' }
  end
end
