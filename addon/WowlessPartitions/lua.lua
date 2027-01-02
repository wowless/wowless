local _, G = ...

G.Forbidden = {
  GetCow = function(self)
    return self.cow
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
    self.loaded = self
  end,
  cow = 'public',
}

_G.WowlessPartitionsGlobalMixin = { cow = 'global' }

_G.WowlessPartitionsScript = function(self)
  self.loaded = self
end

-- After the functions above because tests expect errors from their lines.
G.Inbound.CaptureInbound = function(self)
  _G.WowlessPartitionsInbound = self
end
