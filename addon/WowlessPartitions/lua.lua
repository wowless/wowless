local _, G = ...

G.Forbidden = {
  GetCow = function(self)
    return self.cow
  end,
  OnLoad = function()
    _G.WowlessPartitionsForbiddenLoad = true
  end,
  cow = 'forbidden',
}

G.Inbound = {
  GetInboundCow = function(self)
    return self.cow
  end,
  SetInboundCow = function(self)
    self.cow = 'inbound'
  end,
}

G.Public = {
  OnLoad = function(self)
    _G.WowlessPartitionsPublicLoad = { cow = self.cow, public = self == _G.WowlessPartitionsPublicScripts }
  end,
  cow = 'public',
}
