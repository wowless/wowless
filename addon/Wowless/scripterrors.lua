local _, G = ...

-- SCRIPT_ERROR model, for products with config.runtime.scripterror
-- (12.2.0+). Lua errors and runtime messages arrive as one stream, in the
-- order they occurred; tests expect entries with G.ExpectScriptError in
-- that same order. Only errorType and errorText are compared: wowless
-- does not model the client's stack and locals text.
if not G.ScriptErrorModel then
  return
end

G.ActualScriptErrors = {}
G.ExpectedScriptErrors = {}

local errorTypeNames = {}
for name, value in pairs(_G.Enum.ScriptErrorType) do
  errorTypeNames[value] = name
end

local function format(errorType, text)
  return (errorTypeNames[errorType] or tostring(errorType)) .. ': ' .. tostring(text)
end

function G.ExpectScriptError(typeName, text)
  local errorType = _G.Enum.ScriptErrorType[typeName]
  assert(errorType, typeName)
  table.insert(G.ExpectedScriptErrors, format(errorType, text))
end

local frame = CreateFrame('Frame')
frame:RegisterEvent('SCRIPT_ERROR')
frame:SetScript('OnEvent', function(_, _, errorType, text)
  table.insert(G.ActualScriptErrors, format(errorType, text))
end)
G.ScriptErrorListener = frame
