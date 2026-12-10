local maxScriptErrorsPerFrame = 200

return function(datalua, events)
  local SendEvent = events.SendEvent
  local pending = {}

  local function QueueScriptError(typeName, text, stack, locals)
    local errorType = datalua.globals.Enum.ScriptErrorType[typeName]
    assert(errorType, typeName)
    table.insert(pending, { errorType = errorType, locals = locals, stack = stack, text = text })
  end

  -- C_ScriptErrors.Add
  local function Add(errorMessage, stack, locals)
    QueueScriptError('Lua', errorMessage, stack, locals)
  end

  local function QueueLuaError(text)
    QueueScriptError('Lua', text, '', '')
  end

  local function QueueRuntimeError(text)
    QueueScriptError('Runtime', text, '', '')
  end

  local function DrainScriptErrors()
    for i = 1, math.min(#pending, maxScriptErrorsPerFrame) do
      local e = pending[i]
      SendEvent('SCRIPT_ERROR', e.errorType, e.text, e.stack, e.locals)
    end
    table.wipe(pending)
  end

  return {
    Add = Add,
    DrainScriptErrors = DrainScriptErrors,
    QueueLuaError = QueueLuaError,
    QueueRuntimeError = QueueRuntimeError,
  }
end
