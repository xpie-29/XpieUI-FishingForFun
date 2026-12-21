-- Account-wide catch history: learned zones and pools, the journal collection, and
-- personal records. Everything here is in XpieFFF_DB, shared by all characters.
--
--   learned.zones[itemID][uiMapID] = times caught   (raw map from the catch, any map type)
--   learned.pools[gameObjectID][itemID] = times caught
--   collection[itemID] = { count = n, first = time, last = time }   (all fishing loot)
--   spots[key] = { map = zoneMapID|nil, zone = "Zone"|nil, subzone = "Subzone"|nil, count = n,
--                  fish = { [itemID] = n }, first = time, last = time }
--       every catch at a spot (zone + subzone), all loot, kept forever. key = SpotKey(catch).
--       zone text is kept only when there's no map ID (instances). Subzone text is the client's
--       localized name: the game has no subzone ID for the player's position.
--   records[itemID] = {
--       best  = { w = lb, t = time, map = zoneMapID|nil, char = "Name-Realm" },
--       zones = { [zoneMapID] = { w = lb, t = time } },
--   }
-- Records only exist for fish that were caught with a weight (Phase 2 on). Catches from
-- before weights existed still count in collection.
--
-- Fires:
--   NEW_FISH (catch)             first ever catch of a fish
--   NEW_RECORD (catch, previous) beat the species record; previous is the old weight
local _, ns = ...
local FFF = ns.FFF
local L = ns.L

local ZONE_MAP_TYPE = Enum.UIMapType and Enum.UIMapType.Zone or 3

-- The zone a map belongs to: sub-zone maps (e.g. New Tinkertown) climb to their zone
-- (Dun Morogh). Continents and above, or maps we can't read, return themselves.
function FFF.GetZoneMapID(mapID)
	local id = mapID
	for _ = 1, 10 do
		local info = id and C_Map.GetMapInfo(id)
		if not info or info.mapType <= ZONE_MAP_TYPE then
			return info and info.mapType == ZONE_MAP_TYPE and id or mapID
		end
		if not info.parentMapID or info.parentMapID == 0 then
			return mapID
		end
		id = info.parentMapID
	end
	return mapID
end

local function Increment(t, key)
	t[key] = (t[key] or 0) + 1
end

local function CharacterName()
	local name, realm = UnitFullName("player")
	if not name then
		return nil
	end
	return realm and realm ~= "" and (name .. "-" .. realm) or name
end

-- Where new fish and personal bests are announced (settings.announceTo): "off", "self" (your own
-- chat window), or a chat type other players see: "PARTY", "INSTANCE_CHAT", "GUILD". Addons can send
-- those three at any time. SAY and YELL outdoors need a key press or click to send
-- (C_ChatInfo.SendChatMessage, warcraft.wiki.gg), and a catch isn't one, so they aren't offered; nor
-- are the global channels. Not in that group or guild right now: your own chat window instead.
-- Saved before the dropdown: announce = false means "off".
FFF.ANNOUNCE_CHANNELS = { "PARTY", "INSTANCE_CHAT", "GUILD" }

function FFF:GetAnnounceTo()
	local settings = self.db.settings
	return settings.announceTo or (settings.announce == false and "off") or "self"
end

local function CanSend(chatType)
	if chatType == "PARTY" then
		return IsInGroup(LE_PARTY_CATEGORY_HOME)
	elseif chatType == "INSTANCE_CHAT" then
		return IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
	elseif chatType == "GUILD" then
		return IsInGuild()
	end
	return false
end

-- ownText: for your chat window (with the addon's name). chatText: plain, for other players.
function FFF:Announce(ownText, chatText)
	local to = self:GetAnnounceTo()
	if to == "off" then
		return
	end
	if to ~= "self" and CanSend(to) then
		C_ChatInfo.SendChatMessage(chatText, to)
	else
		self:Print(ownText)
	end
end

local function ItemLink(itemID)
	local _, link = C_Item.GetItemInfo(itemID)
	return link or ("item:%d"):format(itemID)
end

function FFF.SpotKey(catch)
	return ("%s\t%s"):format(catch.zoneMap or catch.zone or "?", catch.subzone or "")
end

-- "Zone: Subzone", or just "Zone".
function FFF.SpotName(map, zone, subzone)
	local zoneName = FFF.GetMapName(map) or zone or "?"
	return subzone and (zoneName .. ": " .. subzone) or zoneName
end

-- Adds a catch to the permanent spot totals. Also used to backfill old session history.
function FFF.AddSpotCatch(spots, catch)
	local key = FFF.SpotKey(catch)
	local spot = spots[key]
	if not spot then
		spot = {
			map = catch.zoneMap,
			zone = not catch.zoneMap and catch.zone or nil,
			subzone = catch.subzone,
			count = 0,
			fish = {},
			first = catch.t,
		}
		spots[key] = spot
	end
	spot.count = spot.count + catch.qty
	spot.fish[catch.item] = (spot.fish[catch.item] or 0) + catch.qty
	spot.first = math.min(spot.first, catch.t)
	spot.last = math.max(spot.last or catch.t, catch.t)
	return spot
end

local function Learn(catch)
	local db = FFF.db
	local item = catch.item

	if catch.map then
		db.learned.zones[item] = db.learned.zones[item] or {}
		Increment(db.learned.zones[item], catch.map)
	end
	if catch.object then
		db.learned.pools[catch.object] = db.learned.pools[catch.object] or {}
		Increment(db.learned.pools[catch.object], item)
	end

	FFF.AddSpotCatch(db.spots, catch)

	local entry = db.collection[item]
	local isNew = not entry
	if isNew then
		entry = { count = 0, first = catch.t }
		db.collection[item] = entry
	end
	entry.count = entry.count + catch.qty
	entry.last = catch.t
	return isNew
end

-- Returns the previous species best when this catch beats it (0 when there was none).
local function Record(catch)
	if not catch.weight then
		return nil
	end
	local records = FFF.db.records
	local rec = records[catch.item]
	if not rec then
		rec = { zones = {} }
		records[catch.item] = rec
	end

	local zone = catch.zoneMap
	if zone then
		local zoneBest = rec.zones[zone]
		if not zoneBest or catch.weight > zoneBest.w then
			rec.zones[zone] = { w = catch.weight, t = catch.t }
		end
	end

	local previous = rec.best and rec.best.w or 0
	if catch.weight > previous then
		rec.best = { w = catch.weight, t = catch.t, map = zone, char = CharacterName() }
		return previous
	end
	return nil
end

FFF:On("CATCH", function(self, catch)
	if not self.dbWritable then
		return
	end
	local isNew = Learn(catch)
	if not self.IsFish(catch.item) then
		return
	end
	local previous = Record(catch)
	if isNew then
		self:Announce(L["New fish added to your collection: %s"]:format(ItemLink(catch.item)),
			L["New fish for my collection: %s"]:format(ItemLink(catch.item)))
		self:Fire("NEW_FISH", catch)
	elseif previous and previous > 0 then
		local text = L["New personal best: %s at %s (was %s)."]:format(ItemLink(catch.item),
			self.FormatWeight(catch.weight), self.FormatWeight(previous))
		self:Announce(text, text)
		self:Fire("NEW_RECORD", catch, previous)
	end
end)

function FFF:GetRecord(itemID)
	return self.db.records[itemID]
end

function FFF:GetCollectionEntry(itemID)
	return self.db.collection[itemID]
end

-- Spots sorted by catches, most first: { { name = "Zone: Subzone", count = n, spot = spot }, ... }.
-- With itemID, only spots where that item was caught, counted for that item.
function FFF:GetTopSpots(itemID, limit)
	local list = {}
	for _, spot in pairs(self.db.spots) do
		local count = itemID and spot.fish[itemID] or (not itemID and spot.count)
		if count and count > 0 then
			list[#list + 1] = { name = self.SpotName(spot.map, spot.zone, spot.subzone), count = count, spot = spot }
		end
	end
	table.sort(list, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.name < b.name
	end)
	if limit and #list > limit then
		for i = #list, limit + 1, -1 do
			list[i] = nil
		end
	end
	return list
end
