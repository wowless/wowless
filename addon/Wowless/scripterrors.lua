local _, G = ...

-- SCRIPT_ERROR implementation of the error reporting API described in
-- init.lua. Lua errors and runtime messages arrive as one stream in the
-- order they occurred, so XML-time messages need no staging. Every
-- expected entry has empty stack and locals.
if not _G.WowlessData.Config.runtime.scripterror then
  return
end

G.ActualErrors = {}
G.ExpectedErrors = {}
local frame = CreateFrame('Frame')
frame:RegisterEvent('SCRIPT_ERROR')
frame:SetScript('OnEvent', function(_, _, ...)
  table.insert(G.ActualErrors, { ... })
end)

function G.ExpectRuntimeError(msg)
  table.insert(G.ExpectedErrors, { _G.Enum.ScriptErrorType.Runtime, msg, '', '' })
end
G.ExpectXmlRuntimeError = G.ExpectRuntimeError

function G.ExpectLuaError(msg)
  table.insert(G.ExpectedErrors, { _G.Enum.ScriptErrorType.Lua, msg, '', '' })
end

function G.ReportErrors()
  frame:UnregisterAllEvents()
  local diff = G.arraydiff(G.ExpectedErrors, G.ActualErrors)
  return 'SCRIPT_ERROR', #diff > 0 and diff or nil
end
