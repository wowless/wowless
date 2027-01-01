return function(self, index)
  -- The client truncates toward zero after subtracting 1, so 0.5 is 1.
  return self.maskTextures[1 + (math.modf(index - 1))]
end
