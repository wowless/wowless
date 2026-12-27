local sorted = require('pl.tablex').sort

-- Reads every product's toc configuration. Returns the Interface value naming
-- every product, and the set of gametype tokens known to any of them, plus some
-- known to none.
return function(readyaml)
  local interfaces = {}
  local gametypes = {}
  for _, product in ipairs(readyaml('data/products.yaml')) do
    local build = readyaml('data/products/' .. product .. '/build.yaml')
    local toccfg = readyaml('data/products/' .. product .. '/config.yaml').toc
    interfaces[build.tocversion] = true
    gametypes[toccfg.family:lower()] = true
    gametypes[toccfg.gametype:lower()] = true
    if toccfg.gametypealias then
      gametypes[toccfg.gametypealias] = true
    end
    for k in pairs(toccfg.excludedgametypes) do
      gametypes[k] = true
    end
    if toccfg.tocsuffixalias then
      gametypes[toccfg.tocsuffixalias] = true
    end
  end
  -- gametype names that every product's client is asserted to treat as unknown
  for _, k in ipairs({ 'nonsensegametype', 'wowlabs' }) do
    assert(not gametypes[k], ('%s is supposed to be unknown but some product declares it'):format(k))
    gametypes[k] = true
  end
  local interfacestrs = {}
  for v in sorted(interfaces) do
    table.insert(interfacestrs, tostring(v))
  end
  return table.concat(interfacestrs, ', '), gametypes
end
