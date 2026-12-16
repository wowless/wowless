-- Hooks the minimap zone text button's OnEvent with a secure FrameXML
-- function that stores a computed tooltipText, so the stored value's taint
-- shows the taint this hook runs with. Loaded by the test addon's
-- hookedScriptTaint probe. -- issue #929
local f = _G.MinimapZoneTextButton or _G.MinimapCluster.ZoneTextButton
f:HookScript('OnEvent', _G.MinimapZoneTextButtonMixin.OnEvent)
