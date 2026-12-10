local _, G = ...

-- Error reporting API, the same for both models: LUA_WARNING, or
-- SCRIPT_ERROR on products with config.runtime.scripterror (12.2.0+).
-- * G.ExpectRuntimeError(msg): expect a message from an actual Lua call
--   (CreateFrame, bindScript).
-- * G.ExpectXmlRuntimeError(msg): expect a message from XML processing
--   (anchor resolution, unrecognized elements).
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
  G.ExpectXmlRuntimeError = G.ExpectRuntimeError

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

  -- Mirrors wowless's own warningqueue/xmlwarningqueue split: every
  -- LUA_WARNING is queued for next-frame delivery, none fire inline, so
  -- that alone isn't a reason to track two buckets. The real distinction
  -- is XML-time warnings, which stage separately and only get dumped into
  -- the main warning queue once a frame has passed, versus warnings from an
  -- actual Lua call, which queue directly. XML-time expectations stage here
  -- too; a single After(0) call moves the whole batch across at once, since
  -- ordering among multiple After(0) callbacks isn't guaranteed.
  local expectedXml = {}
  function G.ExpectXmlRuntimeError(msg)
    table.insert(expectedXml, msg)
  end
  _G.C_Timer.After(0, function()
    for _, v in ipairs(expectedXml) do
      table.insert(G.ExpectedErrors, v)
    end
    table.wipe(expectedXml)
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
