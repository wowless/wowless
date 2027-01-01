local f = _G.CreateFrame('Frame')
_G.WowlessFullMaskedTextureStartupCalls = {
  { pcall(f.CreateTexture, f, 'WowlessFullMaskedTextureStartup1') },
  { pcall(f.CreateTexture, f, 'WowlessFullMaskedTextureStartup2') },
}
