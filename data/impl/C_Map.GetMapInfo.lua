local sql = ...
-- C_Map.GetMapInfo may return nothing, so a map with no row returns no values,
-- not the nil the table lookup yields.
return function(uiMapID)
  local info = sql(uiMapID)
  if info then
    return info
  end
end
