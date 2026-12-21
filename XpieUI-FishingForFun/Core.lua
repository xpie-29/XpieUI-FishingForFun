-- The addon object, from XpieUI: Core (XpieUI:NewAddon, Libs/Addon.lua in the core). It brings:
--   FFF:RegisterEvent(event)   game events go to FFF:EVENT_NAME(...)
--   FFF:On(message, fn)        internal messages: FFF:Fire("CATCH", catch) reaches FFF:On("CATCH", ...)
--                              here, and other XpieUI addons as "fff.CATCH". Each game event has exactly
--                              one handler; the module that owns it re-broadcasts what others need.
--   FFF:Print  FFF:Debug  FFF.IsSecret  FFF.title  FFF.version
--   FFF.db / FFF.charDB / FFF.dbWritable   set before the DB_READY message (Database.lua)
--   FFF:OpenSettings(page)     the settings page, or a subpage: "log", "journal", "other" (Options.lua)
--   FFF:OnSlash(msg)           /xui fff ... (Slash.lua)
-- Other addons loading later (Blizzard_Professions, loaded on demand) arrive as the ADDON_LOADED message.
local ADDON_NAME, ns = ...

local options = {
	folder = ADDON_NAME,
	title = "XpieUI: Fishing For Fun",
	needs = 1, -- XpieUI.API 1 is the first core, so this always starts
	slash = "fff",
}
for key, value in pairs(ns.SAVED_DATA) do
	options[key] = value
end

local FFF = XpieUI:NewAddon("fff", options)
ns.FFF = FFF
FFF.L = ns.L

-- Public handle for data packs (separate addons can't see this addon's private table):
-- XpieFFF.RegisterPack and friends (API.lua). The same object is XpieUI:GetAddon("fff").
_G.XpieFFF = FFF
