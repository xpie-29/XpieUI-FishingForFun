local ADDON_NAME, ns = ...

local FFF = {}
ns.FFF = FFF
FFF.L = ns.L

-- Public handle for data packs (separate addons can't see this addon's private table).
_G.XpieFFF = FFF

FFF.ADDON_NAME = ADDON_NAME
FFF.DISPLAY_NAME = "XpieUI - Fishing For Fun"

local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
if not version or version:find("@", 1, true) then
	version = "dev"
end
FFF.version = version

function FFF:Print(...)
	print("|cff33ccff" .. self.DISPLAY_NAME .. "|r:", ...)
end

-- Event dispatch: FFF:EVENT_NAME(...) handles EVENT_NAME.
local eventFrame = CreateFrame("Frame")
FFF.eventFrame = eventFrame

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local handler = FFF[event]
	if handler then
		handler(FFF, ...)
	end
end)

function FFF:RegisterEvent(event)
	eventFrame:RegisterEvent(event)
end

function FFF:UnregisterEvent(event)
	eventFrame:UnregisterEvent(event)
end

function FFF:ADDON_LOADED(name)
	if name ~= ADDON_NAME then
		return
	end
	self:UnregisterEvent("ADDON_LOADED")
	self:InitDatabase()
end

FFF:RegisterEvent("ADDON_LOADED")
