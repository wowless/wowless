return function(datalua, scripterrorqueue, uiobjects, uiobjecttypes, warningqueue)
  local scripterror = datalua.config.runtime.scripterror
  local QueueLuaError = scripterrorqueue.QueueLuaError
  local QueueWarning = warningqueue.QueueWarning
  local UserData = uiobjects.UserData
  local GetObjectType = uiobjecttypes.GetObjectType
  local currentFn

  -- elune's reference error handler (f_errorhandler/f_errorobjname in
  -- lbaselib.c) substitutes a "*:" script source token with the name of the
  -- frame found in the erroring function's first local, but only if that
  -- frame's userdata has a __name metamethod. Wowless's uiobject userdata is
  -- exposed directly to the sandbox and must stay bare (no metatable), so we
  -- replicate the substitution here instead, using wowless's own uiobject
  -- registry to resolve the name field (as GetClickFrame does), falling back
  -- to the object's type name (as GetObjectType does) when it has no name;
  -- confirmed against the real client. Level 4 (relative to this function)
  -- is empirically the function that errored: 1 is this function, 2 is the
  -- dispatcher below, 3 is an elune-internal C frame that invokes the
  -- dispatcher on behalf of f_errorhandler, and 4 is the erroring function.
  local function SubstituteObjectName(msg)
    local s, e = string.find(msg, '*:', 1, true)
    if not s then
      return msg
    end
    local info = debug.getinfo(4, 'S')
    if not info or string.sub(info.source, 1, 1) ~= '*' then
      return msg
    end
    local _, frame = debug.getlocal(4, 1)
    if type(frame) ~= 'table' then
      return msg
    end
    local ud = UserData(frame)
    if not ud then
      return msg
    end
    local name = ud.name or GetObjectType(ud)
    return string.sub(msg, 1, s - 1) .. name .. string.sub(msg, e)
  end

  seterrorhandler(function(msg)
    if type(msg) == 'string' then
      msg = SubstituteObjectName(msg)
    end
    if scripterror then
      -- Every error reaching the handler is also delivered as a Lua
      -- SCRIPT_ERROR. What a throwing handler adds on top of that has not
      -- been established on a real client, so nothing extra is queued.
      QueueLuaError(tostring(msg))
      pcall(currentFn, msg)
    else
      local ok, err = pcall(currentFn, msg)
      if not ok then
        QueueWarning(err)
      end
    end
  end)

  local function geterrorhandler()
    return currentFn
  end

  local function seterrorhandler(fn)
    currentFn = fn
  end

  return {
    geterrorhandler = geterrorhandler,
    seterrorhandler = seterrorhandler,
  }
end
