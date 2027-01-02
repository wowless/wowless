-- Everything we try on a frame's forbidden table. Some errors name these lines.
_G.WowlessPartitionsTableOps = {
  canaccesstable = function(t)
    return _G.canaccesstable(t)
  end,
  chainget = function(t)
    return setmetatable({}, { __index = t }).cow
  end,
  chainset = function(t)
    setmetatable({}, { __newindex = t }).horse = 'neigh'
  end,
  concat = function(t)
    return table.concat(t, ',')
  end,
  equal = function(t)
    return t == t, t == {}
  end,
  freeze = function(t)
    return _G.table.freeze(t)
  end,
  get = function(t)
    return t.cow
  end,
  getmetatable = function(t)
    return getmetatable(t)
  end,
  getmissing = function(t)
    return t.missing
  end,
  insert = function(t)
    table.insert(t, 'neigh')
  end,
  ipairs = function(t)
    return type(ipairs(t))
  end,
  ipairsnext = function(t)
    local f, s, i = ipairs(t)
    return f(s, i)
  end,
  isfrozen = function(t)
    return _G.table.isfrozen(t)
  end,
  length = function(t)
    return #t
  end,
  metaget = function(t)
    return getmetatable(setmetatable({}, t))
  end,
  metaindex = function(t)
    return setmetatable({}, t).missing
  end,
  metalength = function(t)
    return #setmetatable({}, t)
  end,
  metaset = function(t)
    setmetatable({}, t).horse = 'neigh'
  end,
  metatostring = function(t)
    return tostring(setmetatable({}, t))
  end,
  next = function(t)
    return next(t)
  end,
  pairs = function(t)
    return type(pairs(t))
  end,
  pairsnext = function(t)
    local f, s, k = pairs(t)
    return f(s, k)
  end,
  rawequal = function(t)
    return rawequal(t, t)
  end,
  rawget = function(t)
    return rawget(t, 'cow')
  end,
  rawset = function(t)
    rawset(t, 'horse', 'neigh')
  end,
  remove = function(t)
    return table.remove(t)
  end,
  securecopy = function(t)
    return _G.securecopy(t)
  end,
  set = function(t)
    t.cow = 'moo'
  end,
  setmetatable = function(t)
    setmetatable(t, {})
  end,
  setnew = function(t)
    t.horse = 'neigh'
  end,
  sort = function(t)
    table.sort(t)
  end,
  tostring = function(t)
    return type(tostring(t))
  end,
  type = function(t)
    return type(t)
  end,
  unpack = function(t)
    return unpack(t)
  end,
  wipe = function(t)
    _G.wipe(t)
  end,
}
