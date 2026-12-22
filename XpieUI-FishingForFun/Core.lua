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
	needs = 1, -- XpieUI.API 1 is the first core
	-- Every XpieUI: Core lib these files look up, at the version they need (a test keeps this in step).
	-- Missing one, or a lib too old: the addon stays off (with /xui debug on, debug lines say why).
	libs = {
		Addon = 3, Locale = 1, Settings = 2, Notify = 4, Format = 1, ItemCache = 1, Keys = 1, Style = 2,
		Window = 1, StatsList = 1, CollectionGrid = 1, RankBar = 1, ProfessionTab = 1,
		Map = 2, Professions = 1, GuideCard = 1, StandingBar = 1, AchievementStyle = 3, TreeList = 1, MapView = 1,
	},
	slash = "fff",
}
for key, value in pairs(ns.SAVED_DATA) do
	options[key] = value
end

local FFF = XpieUI:NewAddon("fff", options)
ns.FFF = FFF
-- Core too old: stay off. Every later file stops too (`if not FFF then return end`, before its lib lookups).
if not FFF then return end
FFF.L = ns.L

-- Public handle for data packs (separate addons can't see this addon's private table):
-- XpieFFF.RegisterPack and friends (API.lua). The same object is XpieUI:GetAddon("fff").
_G.XpieFFF = FFF
