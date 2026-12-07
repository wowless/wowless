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
