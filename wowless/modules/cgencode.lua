local bubblewrap = require('wowless.bubblewrap')

return function(addons, events, log, luaobjects, uiobjects, units, xmleval)
  local function CreateLuaObject(typename)
    return luaobjects.CreateProxy(luaobjects.Create(typename))
  end

  local function CreateUiObject(typename)
    return xmleval.CreateUIObject(string.lower(typename)).luarep
  end

  local function GetUiAddon(value)
    return addons.addons[tonumber(value) or tostring(value):lower()]
  end

  local function FireProtected(taint)
    events.SendEvent('ADDON_ACTION_FORBIDDEN', taint, 'UNKNOWN()')
  end

  local function RaisePendingMethodError(id, method)
    local obj = uiobjects.userdata[id]
    xmleval.RaisePendingError(('%s:%s(): '):format(obj.name or obj:GetObjectType(), method))
  end

  local function RaiseUnprefixedPendingError()
    xmleval.RaisePendingError('')
  end

  -- Indexes 1 and 2 are accessed from C via lua_rawgeti for hot-path
  -- array-part lookups (no hashing). Keep uiobjects.userdata at 1 and
  -- xmleval.pendingErrors at 2.
  return {
    uiobjects.userdata,
    xmleval.pendingErrors,
    FireProtected = bubblewrap(FireProtected),
    GetUiAddon = GetUiAddon,
    GetUnit = units.GetUnit,
    Coerce = luaobjects.Coerce,
    CreateLuaObject = CreateLuaObject,
    CreateProxy = luaobjects.CreateProxy,
    CreateUiObject = CreateUiObject,
    log = log,
    RaisePendingMethodError = bubblewrap(RaisePendingMethodError),
    RaiseUnprefixedPendingError = bubblewrap(RaiseUnprefixedPendingError),
  }
end
