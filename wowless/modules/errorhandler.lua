local bubblewrap = require('wowless.bubblewrap')
return function(datalua, scripterrorqueue, security, uiobjects, uiobjecttypes, warningqueue)
  local QueueHandlerError = datalua.config.runtime.scripterror and scripterrorqueue.QueueLuaError
    or warningqueue.QueueWarning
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
  -- confirmed against the real client. Level 5 (relative to this function)
  -- is empirically the function that errored: 1 is this function, 2 is the
  -- dispatcher below, 3 is bubblewrap's C frame, 4 is an elune-internal C
  -- frame that invokes the dispatcher on behalf of f_errorhandler, and 5 is
  -- the erroring function.
  local function SubstituteObjectName(msg)
    local s, e = string.find(msg, '*:', 1, true)
    if not s then
      return msg
    end
    local info = debug.getinfo(5, 'S')
    if not info or string.sub(info.source, 1, 1) ~= '*' then
      return msg
    end
    local _, frame = debug.getlocal(5, 1)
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

  -- Sends msg to the addon's error handler, which runs in the sandbox with
  -- the given taint: the taint of the code that errored, or for a load
  -- error, of the addon being loaded (both client-verified). An error the
  -- handler throws is queued.
  local function ReportError(taint, msg)
    local ok, err = security.CallSandboxAs(taint, currentFn, msg)
    if not ok then
      QueueHandlerError(err)
    end
  end

  -- Elune calls the dispatcher from the sandbox, so it is a host function
  -- like any other.
  seterrorhandler(bubblewrap(function(msg)
    if type(msg) == 'string' then
      msg = SubstituteObjectName(msg)
    end
    ReportError(_G.THETAINT, msg)
  end))

  local function geterrorhandler()
    return currentFn
  end

  local function seterrorhandler(fn)
    currentFn = fn
  end

  return {
    ReportError = ReportError,
    geterrorhandler = geterrorhandler,
    seterrorhandler = seterrorhandler,
  }
end
