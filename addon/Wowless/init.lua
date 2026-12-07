local _, G = ...
_G.Wowless = G
_G.assertEquals = G.assertEquals

-- A real client only prefixes XML-parsing LUA_WARNINGs with a file:line
-- when this cvar is on (default). Forcing it off here -- which affects a
-- real client running this same addon too -- means neither side needs to
-- track/replicate the surprising rules for how that prefix gets built;
-- see issue #864.
_G.C_CVar.SetCVar('enableSourceLocationLookup', '0')

G.testsuite = {}
G.GameTypes = {}

-- Error reporting API shared by both models; this file implements it for
-- LUA_WARNING products, scripterrors.lua for SCRIPT_ERROR products
-- (config.runtime.scripterror, 12.2.0+):
-- * G.ExpectRuntimeError(msg): expect a message from an actual Lua call
--   (CreateFrame, bindScript).
-- * G.ExpectXmlRuntimeError(msg): expect a message from XML processing
--   (anchor resolution, unrecognized elements).
-- * G.ExpectLuaError(msg): expect a Lua error reported by the client, such
--   as one thrown by the error handler itself.
-- * G.ActualErrors / G.ExpectedErrors: the streams being compared.
-- * G.ReportErrors(): stop recording; returns the WowlessTestFailures key
--   and the diff, or nil if there is none.
if _G.WowlessData.Config.runtime.scripterror then
  return
end

if _G.ScriptErrorsFrame then
  _G.ScriptErrorsFrame:UnregisterEvent('LUA_WARNING')
end
G.ActualErrors = {}
G.ExpectedErrors = {}
local frame = CreateFrame('Frame')
frame:RegisterEvent('LUA_WARNING')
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

function G.ReportErrors()
  if _G.ScriptErrorsFrame then
    _G.ScriptErrorsFrame:RegisterEvent('LUA_WARNING')
  end
  frame:UnregisterAllEvents()
  local diff = G.arraydiff(G.ExpectedErrors, G.ActualErrors)
  return 'LUA_WARNING', #diff > 0 and diff or nil
end
