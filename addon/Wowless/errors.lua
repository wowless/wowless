local _, G = ...

-- Error reporting API, the same for both models: LUA_WARNING, or
-- SCRIPT_ERROR on products with config.runtime.scripterror (12.2.0+).
-- * G.ExpectRuntimeError(msg): expect a message from an actual Lua call
--   (CreateFrame, bindScript).
-- * G.ExpectStartupError(msg): expect a message raised by startup
--   loading itself (XML anchor resolution, unrecognized elements,
--   duplicate file loads), which the client reports when startup loading
--   finishes. Only for use during
--   startup loading; afterwards, expectations are already in reported
--   order, so use G.ExpectRuntimeError.
-- * G.ExpectLuaError(msg[, stack, locals]): expect a Lua error reported by
--   the client, such as one thrown by the error handler itself.
-- * G.ExpectHandlerError(msg): expect an error to reach the error handler,
--   which the test addon owns for the whole run.
-- * G.ActualErrors / G.ExpectedErrors: the streams being compared.
-- * G.OriginalErrorHandler: the error handler installed before this one.
-- * G.ReportErrors(): stop recording and restore the error handler; returns
--   the WowlessTestFailures key and the diff, or nil if there is none, then
--   the diff of errors that reached the error handler, or nil if there is
--   none.
G.ActualErrors = {}
G.ExpectedErrors = {}
local handlerErrors = {}
local expectedHandlerErrors = {}
local oldErrorHandler = _G.geterrorhandler()
G.OriginalErrorHandler = oldErrorHandler
_G.seterrorhandler(function(e)
  table.insert(handlerErrors, e)
end)

function G.ExpectHandlerError(msg)
  table.insert(expectedHandlerErrors, msg)
end
local frame = CreateFrame('Frame')
local event

if _G.WowlessData.Config.runtime.scripterror then
  -- Lua errors and runtime messages arrive as one stream in the order they
  -- occurred, so XML-time messages need no staging.
  event = 'SCRIPT_ERROR'
  frame:SetScript('OnEvent', function(_, _, ...)
    table.insert(G.ActualErrors, { ... })
  end)

  function G.ExpectRuntimeError(msg)
    table.insert(G.ExpectedErrors, { _G.Enum.ScriptErrorType.Runtime, msg, '', '' })
  end
  G.ExpectStartupError = G.ExpectRuntimeError

  function G.ExpectLuaError(msg, stack, locals)
    table.insert(G.ExpectedErrors, { _G.Enum.ScriptErrorType.Lua, msg, stack or '', locals or '' })
  end
else
  event = 'LUA_WARNING'
  if _G.ScriptErrorsFrame then
    _G.ScriptErrorsFrame:UnregisterEvent('LUA_WARNING')
  end
  frame:SetScript('OnEvent', function(_, _, warnText)
    table.insert(G.ActualErrors, warnText)
  end)

  function G.ExpectRuntimeError(msg)
    table.insert(G.ExpectedErrors, msg)
  end
  G.ExpectLuaError = G.ExpectRuntimeError

  -- Startup loading reports its own messages when it finishes, after the
  -- messages of CreateFrame and the like made while loading, which report
  -- when they return. So startup expectations are held until
  -- PLAYER_LOGIN, which comes after loading on either kind of load. No
  -- expectation is raised from a login event handler: on a /reload those
  -- messages come before startup loading's, on a fresh login after
  -- (client-verified).
  local expectedStartup = {}
  function G.ExpectStartupError(msg)
    assert(expectedStartup, 'ExpectStartupError is only for startup loading')
    table.insert(expectedStartup, msg)
  end
  local loginFrame = CreateFrame('Frame')
  loginFrame:RegisterEvent('PLAYER_LOGIN')
  loginFrame:SetScript('OnEvent', function()
    loginFrame:UnregisterAllEvents()
    for _, v in ipairs(expectedStartup) do
      table.insert(G.ExpectedErrors, v)
    end
    expectedStartup = nil
  end)
end
frame:RegisterEvent(event)

function G.ReportErrors()
  if event == 'LUA_WARNING' and _G.ScriptErrorsFrame then
    _G.ScriptErrorsFrame:RegisterEvent('LUA_WARNING')
  end
  frame:UnregisterAllEvents()
  if oldErrorHandler then
    _G.seterrorhandler(oldErrorHandler)
  end
  local diff = G.arraydiff(G.ExpectedErrors, G.ActualErrors)
  local handlerDiff = G.arraydiff(expectedHandlerErrors, handlerErrors)
  return event, #diff > 0 and diff or nil, #handlerDiff > 0 and handlerDiff or nil
end
