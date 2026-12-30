local _, G = ...

G.Forbidden = {
  GetCow = function(self)
    return self.cow
  end,
  cow = 'forbidden',
}

G.Inbound = {
  GetInboundCow = function(self)
    return self:GetCow()
  end,
}

G.Public = {
  cow = 'public',
}
