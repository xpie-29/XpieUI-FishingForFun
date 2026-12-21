-- Account-wide catch history: learned zones and pools, the journal collection, and
-- personal records. Everything here is in XpieFFF_DB, shared by all characters.
--
--   learned.zones[itemID][uiMapID] = times caught   (raw map from the catch, any map type)
--   learned.pools[gameObjectID][itemID] = times caught
--   collection[itemID] = { count = n, first = time, last = time }   (all fishing loot)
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

local function ItemLink(itemID)
	local _, link = C_Item.GetItemInfo(itemID)
	return link or ("item:%d"):format(itemID)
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
	local announce = self.db.settings.announce
	if isNew then
		if announce then
			self:Print(L["New fish for your journal: %s"]:format(ItemLink(catch.item)))
		end
		self:Fire("NEW_FISH", catch)
	elseif previous and previous > 0 then
		if announce then
			self:Print(L["New personal best: %s at %s (was %s)."]:format(ItemLink(catch.item),
				self.FormatWeight(catch.weight), self.FormatWeight(previous)))
		end
		self:Fire("NEW_RECORD", catch, previous)
	end
end)

function FFF:GetRecord(itemID)
	return self.db.records[itemID]
end

function FFF:GetCollectionEntry(itemID)
	return self.db.collection[itemID]
end
