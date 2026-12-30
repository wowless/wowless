local _, G = ...

G.Forbidden = {
  GetCow = function(self)
    return self.cow
  end,
  OnLoad = function(self)
    _G.WowlessPartitionsForbiddenLoad = { cow = self.cow, public = self == _G.WowlessPartitionsForbiddenScripts }
  end,
  cow = 'forbidden',
}

G.Inbound = {
  GetInboundCow = function(self)
    return self:GetCow()
  end,
}

G.Public = {
  OnLoad = function(self)
    _G.WowlessPartitionsPublicLoad = { cow = self.cow, public = self == _G.WowlessPartitionsPublicScripts }
  end,
  cow = 'public',
}
