local _, G = ...
G.WowlessSuppressLocalTableMixinLocal = { cow = 'local' }
_G.WowlessSuppressLocalTableMixinLocal = { cow = 'global' }
_G.WowlessSuppressLocalTableMixinGlobal = { cow = 'global' }
