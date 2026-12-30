local name, env = ...
local args = {}
_G.WowlessSuppressLocalTableArgs = args
_G.WowlessSuppressLocalTableRecord = function(key, ...)
  args[key] = { n = select('#', ...), ... }
end
_G.WowlessSuppressLocalTableRecord('toc', ...)
_G.WowlessSuppressLocalTableFunction = function()
  return 'global'
end
env.WowlessSuppressLocalTableFunction = function()
  return name
end
_G.WowlessSuppressLocalTableGlobal = { cow = 'global' }
env.WowlessSuppressLocalTableLocal = { cow = 'local' }
