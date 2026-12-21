local ADDON_NAME, ns = ...

local FFF = {}
ns.FFF = FFF
FFF.L = ns.L

-- Public handle for data packs (separate addons can't see this addon's private table).
_G.XpieFFF = FFF

FFF.ADDON_NAME = ADDON_NAME
FFF.DISPLAY_NAME = "XpieUI: Fishing For Fun"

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

function FFF:RegisterUnitEvent(event, ...)
	eventFrame:RegisterUnitEvent(event, ...)
end

function FFF:UnregisterEvent(event)
	eventFrame:UnregisterEvent(event)
end

-- Internal messages between modules. Each game event has exactly one handler
-- (FFF:EVENT_NAME). The module that owns an event re-broadcasts what others need:
--   FFF:On("CATCH", function(FFF, catch) ... end)
--   FFF:Fire("CATCH", catch)
local callbacks = {}

function FFF:On(message, fn)
	callbacks[message] = callbacks[message] or {}
	table.insert(callbacks[message], fn)
end

function FFF:Fire(message, ...)
	local list = callbacks[message]
	if not list then
		return
	end
	for _, fn in ipairs(list) do
		fn(self, ...)
	end
end

-- 12.0 "secret values": some API results are opaque while restricted (combat).
function FFF.IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- 75 -> "1:15", 3725 -> "1:02:05"
function FFF.FormatDuration(seconds)
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	local s = seconds % 60
	if h > 0 then
		return ("%d:%02d:%02d"):format(h, m, s)
	end
	return ("%d:%02d"):format(m, s)
end

-- Dev-only chat output, toggled with /fff debug. Not localized on purpose.
function FFF:Debug(...)
	if self.debugMode then
		print("|cff999999FFF debug:|r", ...)
	end
end

-- Item names and icons arrive from the server after a request. Windows that show items
-- listen for ITEM_INFO_RECEIVED. C_Item.RequestLoadItemDataByID answers with ITEM_DATA_LOAD_RESULT
-- (Blizzard's AsyncCallbackSystem pairs the two, Blizzard_ObjectAPI 12.1.7); GET_ITEM_INFO_RECEIVED
-- comes from other lookups. Only a fresh client start has names to wait for: after /reload they're cached.
function FFF:GET_ITEM_INFO_RECEIVED(itemID, success)
	self:Fire("ITEM_INFO_RECEIVED", itemID, success)
end
FFF:RegisterEvent("GET_ITEM_INFO_RECEIVED")
function FFF:ITEM_DATA_LOAD_RESULT(itemID, success)
	self:Fire("ITEM_INFO_RECEIVED", itemID, success)
end
FFF:RegisterEvent("ITEM_DATA_LOAD_RESULT")

-- Our own load sets up the database; other addons loading (e.g. Blizzard_Professions, which
-- the game loads on demand) go out as the ADDON_LOADED message.
function FFF:ADDON_LOADED(name)
	if name ~= ADDON_NAME then
		self:Fire("ADDON_LOADED", name)
		return
	end
	self:InitDatabase()
	self:Fire("DB_READY")
end

FFF:RegisterEvent("ADDON_LOADED")
