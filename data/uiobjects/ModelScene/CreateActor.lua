local api, xmleval = ...
return function(self, name, template)
  local actor = api.CreateChildUIObject('actor', self, name, template)
  xmleval.RaisePendingError('')
  return actor
end
