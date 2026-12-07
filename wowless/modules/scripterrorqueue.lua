-- SCRIPT_ERROR delivery, for products with config.runtime.scripterror
-- (12.2.0+, which removed LUA_WARNING; older products use warningqueue).
--
-- Client-verified on 12.2.0.71269:
-- * Lua errors and the runtime messages LUA_WARNING used to carry share
--   one queue, delivered in the order they occurred.
-- * At most 200 are delivered per frame; anything past that in the same
--   frame's drain is dropped, not carried over to the next one.
-- * The payload is always (errorType, errorText, stack, locals). Wowless
--   does not model the client's stack and locals text and always sends
--   empty strings for both.
local maxScriptErrorsPerFrame = 200

return function(datalua, events)
  local SendEvent = events.SendEvent
  local pending = {}

  local function QueueScriptError(typeName, text)
    local errorType = datalua.globals.Enum.ScriptErrorType[typeName]
    assert(errorType, typeName)
    table.insert(pending, { errorType = errorType, text = text })
  end

  local function QueueLuaError(text)
    QueueScriptError('Lua', text)
  end

  local function QueueRuntimeError(text)
    QueueScriptError('Runtime', text)
  end

  local function DrainScriptErrors()
    for i = 1, math.min(#pending, maxScriptErrorsPerFrame) do
      local e = pending[i]
      SendEvent('SCRIPT_ERROR', e.errorType, e.text, '', '')
    end
    table.wipe(pending)
  end

  return {
    DrainScriptErrors = DrainScriptErrors,
    QueueLuaError = QueueLuaError,
    QueueRuntimeError = QueueRuntimeError,
  }
end
